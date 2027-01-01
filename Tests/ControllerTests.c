// No IOKit link, administrator rights, live sockets, or battery required.
#include "../Sources/Controller/State.h"
#include <assert.h>
#include <stdlib.h>

static void checkThresholds(void) {
    for (int limit = 20; limit <= 99; ++limit) {
        for (int drain = 0; drain < 2; ++drain) {
            Policy mode = {limit, true, drain};
            for (int battery = 0; battery <= 100; ++battery) {
                Decision normal = decide(mode, battery, false, false, false);
                assert(normal.pause == (battery >= limit));
                assert(normal.drain == (drain && battery > limit));
                assert(!decide(mode, battery, true, false, true).drain);
                Decision asleep = decide(mode, battery, false, true, false);
                assert(asleep.pause && !asleep.drain);
                assert(decide(mode, battery, true, false, false).pause == (battery >= limit-2));
                mode.enabled = false;
                Decision free = decide(mode, battery, true, false, false);
                assert(!free.pause && !free.drain);
                mode.enabled = true;
            }
            assert(!decide(mode,-1,true,false,false).drain);
            assert(!decide(mode,101,true,false,false).drain);
        }
    }
}

int main(void) {
    checkThresholds();
    Policy request = {50, true, true};
    const char *invalid[] = {"", "h", "d1", "h19", "h-1", "h00", "D50", "d100", "h0a", "q", "demo"};
    for (size_t i = 0; i < sizeof invalid / sizeof invalid[0]; i++) {
        assert(!parseRequest(invalid[i], strlen(invalid[i]), &request));
        assert(request.target == 50 && request.enabled && request.drain);
    }
    char folder[] = "build/policy-test.XXXXXX";
    assert(mkdtemp(folder) && chdir(folder)==0);
    Policy state;
    assert(!loadPolicy("saved", false, &state) && state.enabled && state.target==50);
    assert(!loadPolicy("saved", true, &state) && !state.enabled);
    assert(parseRequest("h80",3,&state) && state.enabled && !state.drain);
    assert(parseRequest("n",1,&state) && !state.enabled);
    assert(!savePolicy("saved",state));
    Policy restored;
    assert(!loadPolicy("saved",false,&restored) && !restored.enabled);
    assert(parseRequest("y",1,&restored) && restored.target == 80 && !restored.drain);
    assert(parseRequest("d67",3,&restored) && restored.enabled && restored.drain);
    assert(!savePolicy("saved",restored));
    assert(!loadPolicy("saved",true,&state) && state.target==67 && state.enabled && state.drain);
    assert(decide(state,68,false,false,false).drain);
    assert(!decide(state,67,false,false,false).drain);
    assert(symlink("saved","saved.new")==0);
    assert(savePolicy("saved",(Policy){55,true,false})!=0);
    assert(!loadPolicy("saved",false,&state) && state.target==67);
    unlink("saved.new");
    FILE *file = fopen("saved","w");
    assert(file);
    fputs("h47nExtra",file);
    fclose(file);
    assert(loadPolicy("saved",false,&state)!=0);
    unlink("saved");
    assert(chdir("../..")==0 && rmdir(folder)==0);
    puts("Controller: all targets, both policies, sleep, clamshell, persistence and corrupt input passed.");
}
