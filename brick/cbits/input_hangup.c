#define _GNU_SOURCE
#include <poll.h>
#include <unistd.h>

#ifdef __linux__
#include <errno.h>
#include <linux/major.h>
#include <pthread.h>
#include <signal.h>
#include <sys/ioctl.h>
#include <sys/sysmacros.h>
#include <termios.h>

/* POLLHUP identifies a lost peer; POLLNVAL and POLLERR alone do not. */
int mockup_input_hung_up(void)
{
    struct pollfd input = { STDIN_FILENO, 0, 0 };
    int ready;
    do {
        ready = poll(&input, 1, 0);
    } while (ready < 0 && errno == EINTR);
    return ready == 1 && (input.revents & POLLHUP) != 0;
}
#endif

/* Capture ownership while stdin is live. After hangup tcgetsid can fail.
   TIOCGDEV resolves /dev/tty aliases; exclude the master explicitly since
   Linux also answers that ioctl with the slave's device number on a master. */
int mockup_input_sends_sighup(void)
{
#ifdef __linux__
    unsigned int device, pty_number;
    if (tcgetsid(STDIN_FILENO) != getpid() ||
        ioctl(STDIN_FILENO, TIOCGPTN, &pty_number) == 0 ||
        ioctl(STDIN_FILENO, TIOCGDEV, &device) < 0)
        return 0;

    unsigned int driver = major(device);
    return driver == PTY_SLAVE_MAJOR ||
           (driver >= UNIX98_PTY_SLAVE_MAJOR &&
            driver < UNIX98_PTY_SLAVE_MAJOR + UNIX98_PTY_MAJOR_COUNT);
#else
    return 0;
#endif
}

/* Do not consume input or wake for ordinary keypresses. The pipe makes
   both waits cancellable when the application finishes. */
int mockup_wait_input_hangup(int cancel_fd, int kernel_sends_hup)
{
    struct pollfd fds[] = {
        { STDIN_FILENO, 0, 0 },
        { cancel_fd, POLLIN, 0 }
    };
    if (poll(fds, 2, -1) < 0)
        return -1;
    if (fds[1].revents)
        return 0;

#ifdef __linux__
    if (kernel_sends_hup && (fds[0].revents & POLLHUP)) {
        /* pty_close wakes poll readers before signalling the session leader.
           Let the installed SIGHUP handler initiate exit. If the caller
           blocked HUP, permit delivery on this OS thread only during ppoll. */
        sigset_t mask;
        int err = pthread_sigmask(SIG_SETMASK, NULL, &mask);
        if (err) {
            errno = err;
            return -1;
        }
        sigdelset(&mask, SIGHUP);
        if (ppoll(&fds[1], 1, NULL, &mask) < 0)
            return -1;
        return 0;
    }
#else
    (void)kernel_sends_hup;
#endif
    return fds[0].revents != 0;
}
