// Run the installed launcher as its own TCC-responsible process for grant.sh.
// If the private API fails, do not probe permissions under the caller's identity.
#include <errno.h>
#include <spawn.h>
#include <stdio.h>
#include <string.h>
#include <sys/wait.h>

extern char **environ;
extern int responsibility_spawnattrs_setdisclaim(posix_spawnattr_t *attrs, int disclaim);

int main(int argc, char *argv[]) {
    if (argc < 2) {
        fprintf(stderr, "usage: %s program [args...]\n", argv[0]);
        return 64;
    }

    posix_spawnattr_t attrs;
    int err = posix_spawnattr_init(&attrs);
    if (err != 0) {
        fprintf(stderr, "posix_spawnattr_init: %s\n", strerror(err));
        return 1;
    }
    err = responsibility_spawnattrs_setdisclaim(&attrs, 1);
    if (err != 0) {
        fprintf(stderr, "responsibility_spawnattrs_setdisclaim: %d\n", err);
        posix_spawnattr_destroy(&attrs);
        return 1;
    }

    pid_t pid;
    err = posix_spawn(&pid, argv[1], NULL, &attrs, &argv[1], environ);
    posix_spawnattr_destroy(&attrs);
    if (err != 0) {
        fprintf(stderr, "%s: %s: %s\n", argv[0], argv[1], strerror(err));
        return 127;
    }

    int status;
    while (waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) {
            perror("waitpid");
            return 1;
        }
    }
    return WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
}
