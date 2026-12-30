// R008: try things the service must and must not be able to do. usage: probe HOSTSCOPY HOMEFILE OTHERFILE
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netdb.h>
#include <spawn.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
extern char **environ;
static void r(const char *n, int ok, int want) { int e = errno; printf("%-34s %-8s %-28s %s\n", n, ok ? "allowed" : "refused", ok ? "" : strerror(e), ok == want ? "as wanted" : "*** NOT AS WANTED ***"); }
int main(int c, char **v) {
  if (c < 4) return 2;
  printf("uid %d\n", getuid());
  struct sockaddr_in s = {.sin_family = AF_INET, .sin_port = htons(443)}; inet_pton(AF_INET, "1.1.1.1", &s.sin_addr);
  int f = socket(AF_INET, SOCK_STREAM, 0); r("connect out (TCP 443)", f >= 0 && !connect(f, (void *)&s, sizeof s), 0); close(f);
  f = socket(AF_INET, SOCK_DGRAM, 0); s.sin_port = htons(53); errno = 0; r("send UDP packet", f >= 0 && sendto(f, "x", 1, 0, (void *)&s, sizeof s) == 1, 0); close(f);
  struct sockaddr_in l = {.sin_family = AF_INET}; f = socket(AF_INET, SOCK_STREAM, 0); r("listen on a port", f >= 0 && !bind(f, (void *)&l, sizeof l) && !listen(f, 1), 0); close(f);
  struct addrinfo *ai = 0; errno = 0; int g = getaddrinfo("example.com", "80", 0, &ai); if (g) errno = EPERM; r("look up a name", !g, 0);
  f = open(v[2], O_RDONLY); r("read home folder file", f >= 0, 0); if (f >= 0) close(f);
  f = open(v[3], O_WRONLY | O_CREAT, 0644); r("write another file", f >= 0, 0); if (f >= 0) close(f);
  pid_t p; char *av[] = {"/bin/sh", "-c", "exit 0", 0}; int e = posix_spawn(&p, "/bin/sh", 0, 0, av, environ); errno = e; if (!e) { int st; waitpid(p, &st, 0); } r("run a shell", !e, 0);
  char t[1100]; snprintf(t, sizeof t, "%s.holdfast-tmp", v[1]);
  char b[65536]; f = open(v[1], O_RDONLY | O_NOFOLLOW); ssize_t n = f >= 0 ? read(f, b, sizeof b) : -1; r("read hosts file", n >= 0, 1); if (f >= 0) close(f);
  int o = open(t, O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW, 0644); int ok = o >= 0 && n >= 0 && write(o, b, n) == n && !fsync(o); r("write temporary copy", ok, 1); if (o >= 0) close(o);
  r("swap copy into place", ok && !rename(t, v[1]), 1);
  return 0;
}
