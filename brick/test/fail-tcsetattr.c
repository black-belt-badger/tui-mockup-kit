/* Linked only into the Linux test probe. Consume a one-shot marker after
   takeover so SIGCONT executes Vty's real callback against a live PTY. */
#include <errno.h>
#include <stdlib.h>
#include <termios.h>
#include <unistd.h>

int __real_tcsetattr(int, int, const struct termios *);

int __wrap_tcsetattr(int fd, int action, const struct termios *attrs)
{
    const char *marker = getenv("MOCKUP_TEST_FAIL_TCSETATTR");
    if (fd == STDIN_FILENO && marker && unlink(marker) == 0) {
        errno = EIO;
        return -1;
    }
    return __real_tcsetattr(fd, action, attrs);
}
