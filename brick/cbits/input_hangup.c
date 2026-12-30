#define _GNU_SOURCE
#include <errno.h>
#include <poll.h>
#include <fcntl.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <sys/socket.h>
#include <signal.h>
#include <unistd.h>

#ifdef __linux__
#include <linux/major.h>
#include <sys/ioctl.h>
#include <sys/sysmacros.h>
#include <termios.h>
#endif

/* SIGHUP belongs to the foreground terminal. Keep its ownership entirely
   in sigaction so handing it back never installs an intermediate SIG_DFL
   or replaces a native callback with an RTS trampoline. */
struct hup_scope {
    struct sigaction previous;
    int reader;
};

#if ATOMIC_INT_LOCK_FREE != 2
#error "SIGHUP notification requires lock-free atomic int operations"
#endif

enum { unused = -1, notified = -2 };
static _Atomic int hup_writer = unused;

static void terminal_hup(int sig)
{
    int saved_errno = errno;
    int fd = atomic_load(&hup_writer);
    (void)sig;
    if (fd >= 0 && atomic_compare_exchange_strong(&hup_writer, &fd, notified)) {
        /* EOF wakes poll, even if a fork inherited the socket. The exchange
           transfers ownership so cleanup cannot close and recycle this fd
           while the signal handler is using it. */
        shutdown(fd, SHUT_WR);
        close(fd);
    }
    errno = saved_errno;
}

int mockup_take_hup(struct hup_scope **out)
{
    struct hup_scope *scope = malloc(sizeof(*scope));
    if (!scope)
        return -1;

    int sockets[2];
#ifdef SOCK_CLOEXEC
    if (socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0, sockets) == -1)
        goto fail_scope;
#else
    if (socketpair(AF_UNIX, SOCK_STREAM, 0, sockets) == -1)
        goto fail_scope;
    if (fcntl(sockets[0], F_SETFD, FD_CLOEXEC) == -1 ||
        fcntl(sockets[1], F_SETFD, FD_CLOEXEC) == -1)
        goto fail_sockets;
#endif
    int available = unused;
    if (!atomic_compare_exchange_strong(&hup_writer, &available, sockets[1])) {
        errno = EBUSY;
        goto fail_sockets;
    }

    struct sigaction action = {0};
    action.sa_handler = terminal_hup;
    action.sa_flags = SA_RESTART;
    sigemptyset(&action.sa_mask);
    if (sigaction(SIGHUP, &action, &scope->previous) == -1) {
        atomic_store(&hup_writer, unused);
        goto fail_sockets;
    }
    *out = scope;
    scope->reader = sockets[0];
    return scope->reader;

fail_sockets: {
    int err = errno;
    close(sockets[0]);
    close(sockets[1]);
    errno = err;
}
fail_scope:
    free(scope);
    return -1;
}

int mockup_release_hup(struct hup_scope *scope, int guard_default)
{
    struct sigaction action = scope->previous;
    if (guard_default && action.sa_handler == SIG_DFL)
        action.sa_handler = SIG_IGN;
    int result = sigaction(SIGHUP, &action, NULL);
    int err = errno;
    int fd = atomic_exchange(&hup_writer, unused);
    if (fd >= 0)
        close(fd);
    close(scope->reader);
    free(scope);
    errno = err;
    return result;
}

/* POLLHUP identifies a lost peer; POLLNVAL and POLLERR alone do not. */
int mockup_tty_hung_up(int fd)
{
    struct pollfd tty = { fd, 0, 0 };
    int ready;
    do {
        ready = poll(&tty, 1, 0);
    } while (ready < 0 && errno == EINTR);
    return ready == 1 && (tty.revents & POLLHUP) != 0;
}

/* Capture ownership while the descriptor is live. After hangup tcgetsid can fail.
   TIOCGDEV resolves /dev/tty aliases; exclude the master explicitly since
   Linux also answers that ioctl with the slave's device number on a master. */
int mockup_tty_sends_sighup(int fd)
{
#ifdef __linux__
    unsigned int device, pty_number;
    if (tcgetsid(fd) != getpid() ||
        ioctl(fd, TIOCGPTN, &pty_number) == 0 ||
        ioctl(fd, TIOCGDEV, &device) < 0)
        return 0;

    unsigned int driver = major(device);
    return driver == PTY_SLAVE_MAJOR ||
           (driver >= UNIX98_PTY_SLAVE_MAJOR &&
            driver < UNIX98_PTY_SLAVE_MAJOR + UNIX98_PTY_MAJOR_COUNT);
#else
    (void)fd;
    return 0;
#endif
}

/* No POLLIN/POLLOUT subscriptions: only terminal loss or cancellation
   should wake this thread. */
int mockup_wait_tty_hangup(int cancel_fd, int hup_fd)
{
    struct pollfd fds[] = {
        { STDIN_FILENO, 0, 0 },
        { STDOUT_FILENO, 0, 0 },
        { cancel_fd, POLLIN, 0 },
        { hup_fd, POLLIN, 0 }
    };
    for (;;) {
        if (poll(fds, 4, -1) < 0)
            return -1;
        if (fds[2].revents)
            return 0;

        if (fds[3].revents || fds[0].revents || (fds[1].revents & POLLHUP))
            return 1;
        /* An invalid or errored output alone is no proof of hangup. Let
           the output operation report it and avoid a busy poll loop. */
        if (fds[1].revents)
            fds[1].fd = -1;
    }
}
