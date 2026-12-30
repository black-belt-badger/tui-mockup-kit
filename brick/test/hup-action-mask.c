#define _GNU_SOURCE
#include <signal.h>

/* The caller supplies NSIG slots. Compare signal membership, not sigset_t
   padding, which libc need not initialize when querying the installed action. */
int probe_hup_mask_members(int *members)
{
    struct sigaction action;
    if (sigaction(SIGHUP, NULL, &action) == -1)
        return -1;

    int count = 0;
    for (int sig = 1; sig < NSIG; ++sig) {
        int member = sigismember(&action.sa_mask, sig);
        if (member == -1)
            return -1;
        if (member)
            members[count++] = sig;
    }
    return count;
}
