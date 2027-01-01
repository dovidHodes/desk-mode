#include <assert.h>
#include <stdlib.h>
#include <stdbool.h>
#include <unistd.h>
#include <stdio.h>
#include <string.h>

#define STATE_FILE "session-state"
static int charge = 84;
static bool shut;
static int pauseBit;
static int adapterBit;
static bool reject;
static int percent(void) {return charge;}
static bool lidClosed(void) {return shut;}
static int chargingPause(int desired) {
    if (reject && desired == 1) return -1;
    assert(desired == 1 || !adapterBit);
    return pauseBit = desired;
}
static int useBattery(int desired) {
    assert(!desired || pauseBit);
    return adapterBit = desired;
}
#include "../Sources/Controller/Session.h"

static void request(const char *wire, const char *expected) {
    int pair[2];
    assert(socketpair(AF_UNIX,SOCK_STREAM,0,pair) == 0);
    assert(write(pair[0],wire,strlen(wire))==(ssize_t)strlen(wire));
    shutdown(pair[0],SHUT_WR);
    handle(pair[1],getuid());
    close(pair[1]);
    char data[256]={0};
    assert(read(pair[0],data,sizeof data-1) >= 0);
    assert(strstr(data,expected));
    close(pair[0]);
}

int main(void) {
    char tmp[]="build/session-test.XXXXXX";
    assert(mkdtemp(tmp) && chdir(tmp)==0);
    current = (Policy){50,true,true};
    request("s","\"limit\":50");
    assert(adapterBit && pauseBit);
    request("h80","\"behavior\":\"hold\"");
    assert(!adapterBit && pauseBit);
    request("d84","\"target\":84");
    assert(!adapterBit && pauseBit);
    request("d65","\"limit\":65");
    assert(adapterBit);
    shut = true;
    request("s","\"draining\":false");
    assert(!adapterBit && pauseBit);
    shut = false;
    request("n","\"limit\":100");
    assert(!adapterBit && !pauseBit);
    assert(!loadPolicy(STATE_FILE,false,&current));
    assert(!current.enabled && current.target==65 && current.drain);
    reject = true;
    request("y","verify");
    assert(!current.enabled && !adapterBit && !pauseBit);
    reject = false;
    request("y","\"limit\":65");
    charge = 65;
    request("s","\"paused\":true");
    assert(!adapterBit && pauseBit);
    charge = 62;
    request("s","\"paused\":false");
    assert(!adapterBit && !pauseBit);
    request("h10","");
    request("d9","");
    assert(current.target == 65 && current.drain);
    unlink(STATE_FILE);
    assert(chdir("../..")==0 && rmdir(tmp)==0);
    puts("Socket: 50 → 80 → 84 → 65 → full, failed write, resume and restart passed.");
}
