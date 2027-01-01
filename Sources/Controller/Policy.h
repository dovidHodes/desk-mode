#ifndef DESK_MODE_POLICY_H
#define DESK_MODE_POLICY_H

#include <stdbool.h>
#include <stddef.h>
#include <string.h>

enum { minTarget = 20, maxTarget = 99, resumeGap = 2 };
typedef struct {
    int target;
    bool enabled;
    bool drain;
} Policy;

typedef struct {
    bool pause;
    bool drain;
} Decision;

static inline bool validTarget(int n) {
    return n >= minTarget && n <= maxTarget;
}

static inline Decision decide(Policy policy, int battery, bool wasPaused,
                              bool sleeping, bool closed) {
    if (!policy.enabled) return (Decision){false, false};
    if (sleeping || battery < 0 || battery > 100) return (Decision){true, false};
    bool pause = battery >= policy.target ||
                 (wasPaused && battery >= policy.target - resumeGap);
    bool drain = policy.drain && !closed && battery > policy.target;
    return (Decision){pause, drain};
}

// Preserve the single-byte requests used by older widgets. The new commands
// carry exactly two decimal digits, never a path, script, or controller key.
static inline bool parseRequest(const char *data, size_t size, Policy *policy) {
    if (size == 1) {
        if (data[0] == 's') return true;
        if (data[0] != 'y' && data[0] != 'n') return false;
        policy->enabled = data[0] == 'y';
        return true;
    }
    if (size != 3 || (data[0] != 'h' && data[0] != 'd')) return false;
    if (data[1] < '0' || data[1] > '9' || data[2] < '0' || data[2] > '9') return false;
    int n = (data[1]-'0')*10 + data[2]-'0';
    if (!validTarget(n)) return false;
    *policy = (Policy){n,true,data[0] == 'd'};
    return true;
}
#endif
