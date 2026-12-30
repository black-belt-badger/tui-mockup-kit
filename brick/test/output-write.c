/* Linked only into the Linux probe. The supervisor arms fd 3 for one
   write, observes the marker, then releases the writer on the same pipe. */
#include <errno.h>
#include <poll.h>
#include <stdlib.h>
#include <unistd.h>

ssize_t __real_write(int, const void *, size_t);

ssize_t __wrap_write(int fd, const void *buf, size_t count)
{
    if (fd == STDOUT_FILENO && getenv("MOCKUP_TEST_OUTPUT_WRITE")) {
        struct pollfd control = { 3, POLLIN, 0 };
        char command, ack;
        if (poll(&control, 1, 0) == 1 && (control.revents & POLLIN)) {
            const char marker[] = "output write pending";
            if (read(3, &command, 1) != 1 ||
                __real_write(fd, marker, sizeof(marker) - 1) != sizeof(marker) - 1 ||
                read(3, &ack, 1) != 1)
                _exit(70);
            if (command == 'e') {
                errno = EIO;
                return -1;
            }
        }
    }
    return __real_write(fd, buf, count);
}
