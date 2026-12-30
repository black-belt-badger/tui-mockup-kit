#define _GNU_SOURCE
#include <errno.h>
#include <poll.h>
#include <signal.h>
#include <unistd.h>

#ifdef __linux__
#include <linux/major.h>
#include <sys/ioctl.h>
#include <sys/sysmacros.h>
#include <termios.h>
#endif

/* The RTS handler table may report Default for SIG_IGN inherited at exec. */
int mockup_sighup_ignored(void)
{
    struct sigaction action;
    if (sigaction(SIGHUP, NULL, &action) == -1)
        return -1;
    return action.sa_handler == SIG_IGN;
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
int mockup_wait_tty_hangup(int cancel_fd)
{
    struct pollfd fds[] = {
        { STDIN_FILENO, 0, 0 },
        { STDOUT_FILENO, 0, 0 },
        { cancel_fd, POLLIN, 0 }
    };
    for (;;) {
        if (poll(fds, 3, -1) < 0)
            return -1;
        if (fds[2].revents)
            return 0;

        if (fds[0].revents || (fds[1].revents & POLLHUP))
            return 1;
        /* An invalid or errored output alone is no proof of hangup. Let
           the output operation report it and avoid a busy poll loop. */
        if (fds[1].revents)
            fds[1].fd = -1;
    }
}
