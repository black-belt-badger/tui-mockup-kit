#define _GNU_SOURCE
#include <errno.h>
#include <signal.h>
#include <unistd.h>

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

/* stderr is a supervisor-owned regular file. write is async-signal-safe. */
static void caller_hup(int sig)
{
    static const char message[] = "caller handled SIGHUP\n";
    static const char wrong[] = "native SIGHUP delivery mask mismatch\n";
    int saved_errno = errno;
    sigset_t blocked;
    if (sig == SIGHUP && sigprocmask(SIG_BLOCK, NULL, &blocked) == 0 &&
        sigismember(&blocked, SIGUSR1) == 1 && sigismember(&blocked, SIGTERM) == 1)
        (void)write(STDERR_FILENO, message, sizeof(message) - 1);
    else
        (void)write(STDERR_FILENO, wrong, sizeof(wrong) - 1);
    errno = saved_errno;
}

int probe_install_native_hup(void)
{
    struct sigaction action = {0};
    action.sa_handler = caller_hup;
    action.sa_flags = SA_RESTART;
    sigemptyset(&action.sa_mask);
    sigaddset(&action.sa_mask, SIGUSR1);
    sigaddset(&action.sa_mask, SIGTERM);
    return sigaction(SIGHUP, &action, NULL);
}

int probe_native_hup_matches(void)
{
    struct sigaction action;
    if (sigaction(SIGHUP, NULL, &action) == -1)
        return -1;
    return !(action.sa_flags & SA_SIGINFO) && (action.sa_flags & SA_RESTART) &&
           action.sa_handler == caller_hup;
}
