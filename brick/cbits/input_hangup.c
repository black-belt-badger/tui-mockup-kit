#define _GNU_SOURCE
#include <errno.h>
#include <poll.h>
#include <unistd.h>

#ifdef __linux__
#include <linux/major.h>
#include <pthread.h>
#include <signal.h>
#include <sys/ioctl.h>
#include <sys/sysmacros.h>
#include <termios.h>
#endif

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
   should wake this thread. Track which endpoint owns the controlling PTY. */
int mockup_wait_tty_hangup(int cancel_fd, int input_sends_hup, int output_sends_hup)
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

#ifdef __linux__
        if ((input_sends_hup && (fds[0].revents & POLLHUP)) ||
            (output_sends_hup && (fds[1].revents & POLLHUP))) {
            /* The session leader must receive the kernel SIGHUP before
               teardown restores the caller's signal disposition. */
            sigset_t mask;
            int err = pthread_sigmask(SIG_SETMASK, NULL, &mask);
            if (err) {
                errno = err;
                return -1;
            }
            sigdelset(&mask, SIGHUP);
            if (ppoll(&fds[2], 1, NULL, &mask) < 0)
                return -1;
            return 0;
        }
#else
        (void)input_sends_hup;
        (void)output_sends_hup;
#endif
        if (fds[0].revents || (fds[1].revents & POLLHUP))
            return 1;
        /* An invalid or errored output alone is no proof of hangup. Let
           the output operation report it and avoid a busy poll loop. */
        if (fds[1].revents)
            fds[1].fd = -1;
    }
}
