#ifndef DESK_MODE_SESSION_H
#define DESK_MODE_SESSION_H
#include "State.h"
#include <poll.h>
#include <sys/socket.h>
#include <sys/types.h>

// The service calls these on a single thread. Tests provide four hardware
// functions with identical signatures and a state file in a temporary directory.
static Policy current;
static bool paused, draining, asleep;
static int level;

static int syncCharge(Policy policy) {
    level = percent();
    // Reconnect external power before ever permitting a charge.
    Decision plan = decide(policy, level, paused, asleep, policy.enabled && level > policy.target && lidClosed());
    bool wantDrain = plan.drain;
    if (!wantDrain && useBattery(0) != 0) return -1;
    draining = false;
    bool wantPause = plan.pause;
    if (policy.enabled && level < 0) {
        paused = chargingPause(1) == 1;
        return -1;
    }
    if (chargingPause(wantPause) != (int)wantPause) return -1;
    paused = wantPause;
    if (wantDrain) {
        // A Mac that rejects the adapter request can still hold its charge.
        draining = useBattery(1) == 1;
        if (!draining && useBattery(0) != 0) return -1;
    }
    return 0;
}
static void handle(int fd, uid_t owner) {
    uid_t uid;
    gid_t gid;
    if (getpeereid(fd,&uid,&gid) || (uid != owner && uid != 0)) return;
    struct pollfd input = {.fd=fd, .events=POLLIN};
    char request[3];
    if (poll(&input,1,500) < 1 || read(fd,request,1) != 1) return;
    size_t length = 1;
    if (request[0]=='d' || request[0]=='h') {
        while (length < 3) {
            if (poll(&input,1,400)<1 || read(fd,request+length,1)!=1) return;
            length++;
        }
    }
    Policy next = current;
    if (!parseRequest(request,length,&next)) return;
    bool changed = next.target != current.target || next.enabled != current.enabled || next.drain != current.drain;
    if (request[0] == 's' && !next.enabled) {
        level = percent();
    } else if (syncCharge(next) || (changed && savePolicy(STATE_FILE,next))) {
        if (syncCharge(current)) useBattery(0);
        dprintf(fd,"Could not verify charging. Check compatibility and try again.\n");
        return;
    }
    current = next;
    dprintf(fd,"{\"limit\":%d,\"battery\":%d,\"paused\":%s,\"draining\":%s,"
               "\"target\":%d,\"behavior\":\"%s\"}\n",
               current.enabled ? current.target : 100,level,paused ? "true":"false",
               draining ? "true":"false",current.target,current.drain ? "drain":"hold");
}


#endif
