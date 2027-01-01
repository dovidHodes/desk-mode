#ifndef DESK_MODE_STATE_H
#define DESK_MODE_STATE_H

#include "Policy.h"
#include <fcntl.h>
#include <errno.h>
#include <stdio.h>
#include <unistd.h>

// Root-only directory. A previous installation used a 'full' flag.
static inline int loadPolicy(const char *file, bool legacyFull, Policy *out) {
    char data[5] = {0};
    int fd = open(file, O_RDONLY | O_NOFOLLOW);
    if (fd < 0) {
        if (errno != ENOENT) return -1;
        *out = (Policy){50,!legacyFull,true};
        return 0;
    }
    ssize_t count = read(fd,data,sizeof data);
    close(fd);
    if (count != 4 || (data[3] != 'y' && data[3] != 'n')) return -1;
    return parseRequest(data,3,out) && parseRequest(data+3,1,out) ? 0 : -1;
}

static inline int savePolicy(const char *file, Policy config) {
    if (!validTarget(config.target)) return -1;
    char data[] = {config.drain ? 'd' : 'h', '0'+config.target/10,
                   '0'+config.target%10, config.enabled ? 'y' : 'n'};
    char temp[512];
    int n = snprintf(temp,sizeof temp,"%s.new",file);
    if (n < 0 || n >= (int)sizeof temp) return -1;
    int fd = open(temp, O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW, 0600);
    if (fd < 0) return -1;
    bool ok = write(fd,data,sizeof data) == sizeof data && fsync(fd) == 0;
    if (close(fd) || !ok || rename(temp,file)) {
        unlink(temp);
        return -1;
    }
    return 0;
}
#endif
