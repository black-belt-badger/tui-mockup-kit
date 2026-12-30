/* Linked only into the Linux test probe. Consume a one-shot marker after
   takeover so SIGCONT executes Vty's real callback against a live PTY. */
#include <errno.h>
#include <poll.h>
#include <stdlib.h>
#include <termios.h>
#include <unistd.h>

int __real_tcsetattr(int, int, const struct termios *);

int __wrap_tcsetattr(int fd, int action, const struct termios *attrs)
{
    struct pollfd control = { 3, POLLIN, 0 };
    if (fd == STDIN_FILENO && getenv("MOCKUP_TEST_RESET_INPUT") &&
        poll(&control, 1, 0) == 1 && (control.revents & POLLIN)) {
        const char notice[] = "input restore pending";
        char ack;
        if (read(3, &ack, 1) != 1 || ack != 'r' ||
            write(fd, notice, sizeof(notice) - 1) != sizeof(notice) - 1 ||
            read(3, &ack, 1) != 1)
            _exit(70);
    }
    const char *marker = getenv("MOCKUP_TEST_FAIL_TCSETATTR");
    if (fd == STDIN_FILENO && marker && unlink(marker) == 0) {
        errno = EIO;
        return -1;
    }
    return __real_tcsetattr(fd, action, attrs);
}
