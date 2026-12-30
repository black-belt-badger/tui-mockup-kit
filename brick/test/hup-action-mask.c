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

static int delivery_mask_matches(void)
{
    sigset_t blocked;
    return sigprocmask(SIG_BLOCK, NULL, &blocked) == 0 &&
           sigismember(&blocked, SIGUSR1) == 1 && sigismember(&blocked, SIGTERM) == 1;
}

/* stderr is a supervisor-owned regular file. write is async-signal-safe. */
static void caller_hup(int sig)
{
    static const char message[] = "caller handled SIGHUP\n";
    static const char wrong[] = "native SIGHUP delivery mask mismatch\n";
    int saved_errno = errno;
    if (sig == SIGHUP && delivery_mask_matches())
        (void)write(STDERR_FILENO, message, sizeof(message) - 1);
    else
        (void)write(STDERR_FILENO, wrong, sizeof(wrong) - 1);
    errno = saved_errno;
}

static void caller_hup_info(int sig, siginfo_t *info, void *context)
{
    static const char kernel[] = "SIGHUP SI_KERNEL\n";
    static const char user[] = "SIGHUP SI_USER from supervisor\n";
    static const char wrong[] = "unexpected native SIGHUP payload or delivery mask\n";
    int saved_errno = errno;
    (void)context;
    if (sig != SIGHUP || !info || info->si_signo != SIGHUP || !delivery_mask_matches())
        (void)write(STDERR_FILENO, wrong, sizeof(wrong) - 1);
    else if (info->si_code == SI_KERNEL)
        (void)write(STDERR_FILENO, kernel, sizeof(kernel) - 1);
    else if (info->si_code == SI_USER && info->si_pid == getppid() && info->si_uid == getuid())
        (void)write(STDERR_FILENO, user, sizeof(user) - 1);
    else
        (void)write(STDERR_FILENO, wrong, sizeof(wrong) - 1);
    errno = saved_errno;
}

int probe_native_hup_is_default(void)
{
    struct sigaction action;
    if (sigaction(SIGHUP, NULL, &action) == -1)
        return -1;
    return action.sa_handler == SIG_DFL;
}

static void caller_hup_info_once(int sig, siginfo_t *info, void *context)
{
    static const char wrong[] = "one-shot SIGHUP still armed on handler entry\n";
    int saved_errno = errno;
    if (probe_native_hup_is_default() == 1)
        caller_hup_info(sig, info, context);
    else
        (void)write(STDERR_FILENO, wrong, sizeof(wrong) - 1);
    errno = saved_errno;
}

static struct sigaction native_action(unsigned flags)
{
    struct sigaction action = {0};
    action.sa_flags = flags;
    if (flags & SA_SIGINFO)
        action.sa_sigaction = (flags & SA_RESETHAND) ? caller_hup_info_once : caller_hup_info;
    else
        action.sa_handler = caller_hup;
    sigemptyset(&action.sa_mask);
    sigaddset(&action.sa_mask, SIGUSR1);
    sigaddset(&action.sa_mask, SIGTERM);
    return action;
}

static int install_native_hup(unsigned flags)
{
    struct sigaction action = native_action(flags);
    return sigaction(SIGHUP, &action, NULL);
}

static int native_hup_matches(unsigned flags)
{
    struct sigaction expected = native_action(flags);
    struct sigaction action;
    if (sigaction(SIGHUP, NULL, &action) == -1)
        return -1;
    if (((action.sa_flags ^ expected.sa_flags) & (SA_RESTART | SA_SIGINFO | SA_RESETHAND)) != 0)
        return 0;
    if (flags & SA_SIGINFO)
        return action.sa_sigaction == expected.sa_sigaction;
    return action.sa_handler == expected.sa_handler;
}

int probe_install_native_hup(void)      { return install_native_hup(SA_RESTART); }
int probe_install_native_info_hup(void) { return install_native_hup(SA_RESTART | SA_SIGINFO); }
int probe_native_hup_matches(void)      { return native_hup_matches(SA_RESTART); }
int probe_native_info_hup_matches(void) { return native_hup_matches(SA_RESTART | SA_SIGINFO); }

int probe_install_native_info_once_hup(void)
{
    return install_native_hup(SA_SIGINFO | SA_RESETHAND);
}

int probe_native_info_once_hup_matches(void)
{
    return native_hup_matches(SA_SIGINFO | SA_RESETHAND);
}
