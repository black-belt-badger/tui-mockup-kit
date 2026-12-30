#include <poll.h>
#include <unistd.h>

/* Do not consume input or wake for ordinary keypresses. The pipe makes
   the wait cancellable when the application finishes on a live tty. */
int mockup_wait_input_hangup(int cancel_fd)
{
    struct pollfd fds[] = {
        { STDIN_FILENO, 0, 0 },
        { cancel_fd, POLLIN, 0 }
    };
    if (poll(fds, 2, -1) < 0)
        return -1;
    return fds[0].revents != 0;
}
