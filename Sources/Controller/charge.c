#include <IOKit/IOKitLib.h>
#include <CoreFoundation/CoreFoundation.h>
#include <mach/mach.h>
#include <stdint.h>
#include <stdbool.h>
#include <IOKit/pwr_mgt/IOPMLib.h>
#include <IOKit/IOMessage.h>
#include <stddef.h>
#include <string.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <errno.h>
#include <signal.h>
#include <sys/stat.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <poll.h>

typedef struct {
    uint32_t key;
    uint8_t version[6];
    uint8_t padding[2];
    uint32_t power[4];
    struct { uint32_t size, type; uint8_t attributes; } info;
    uint8_t result, status, command;
    uint32_t value;
    uint8_t bytes[32];
} SMCMessage;

_Static_assert(sizeof(SMCMessage) == 80 && offsetof(SMCMessage, bytes) == 48, "SMC layout");
static io_connect_t smc;
static int sendMessage(SMCMessage *in, SMCMessage *out) {
    size_t size = sizeof *out;
    memset(out,0,sizeof *out);
    kern_return_t kr = IOConnectCallStructMethod(smc, 2, in, sizeof *in, out, &size);
    if (kr != KERN_SUCCESS || size != sizeof *out || out->result) {
        fprintf(stderr,"SMC operation %u failed (%x, %u)\n", in->command, kr, out->result);
        return -1;
    }
    return 0;
}

static int connectSMC(void) {
    io_service_t device = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!device) return -1;
    kern_return_t result = IOServiceOpen(device,mach_task_self(),0,&smc);
    IOObjectRelease(device);
    return result == KERN_SUCCESS ? 0 : -1;
}

// Read back both controller settings after writing. Refuse unfamiliar layouts.
static int control(uint32_t key, int size, int mask, int desired) {
    SMCMessage in = {.key = key, .command = 9}, out;
    if (sendMessage(&in,&out) || out.info.size != (uint32_t)size) return -1;
    in.info.size = size;
    in.command = 5;
    if (sendMessage(&in,&out) || (out.bytes[0] != 0 && out.bytes[0] != mask)) return -1;
    for (int i = 1; i < size; ++i) if (out.bytes[i] != 0) return -1;
    int current = out.bytes[0] == mask;
    if (desired < 0 || desired == current) return current;
    in.command = 6;
    in.bytes[0] = desired ? mask : 0;
    if (sendMessage(&in,&out)) return -1;
    return control(key,size,mask,-1);
}

static int chargingPause(int desired) { return control(0x43485445,4,1,desired); }
static int useBattery(int desired) { return control(0x43484945,1,8,desired); }

static bool lidClosed(void) {
    io_service_t root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"));
    if (!root) return true;
    CFTypeRef flag = IORegistryEntryCreateCFProperty(root,CFSTR("AppleClamshellState"),kCFAllocatorDefault,0);
    IOObjectRelease(root);
    bool closed = !flag || !CFEqual(flag,kCFBooleanFalse);
    if (flag) CFRelease(flag);
    return closed;
}

static int percent(void) {
    io_service_t battery = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"));
    if (!battery) return -1;
    CFTypeRef value = IORegistryEntryCreateCFProperty(battery, CFSTR("CurrentCapacity"), kCFAllocatorDefault, 0);
    IOObjectRelease(battery);
    int n = -1;
    if (value && CFGetTypeID(value)==CFNumberGetTypeID()) CFNumberGetValue(value, kCFNumberIntType, &n);
    if (value) CFRelease(value);
    return n >= 0 && n <= 100 ? n : -1;
}

static int probe(void) {
    int level = percent();
    printf("Battery %d%%\n",level);
    if (connectSMC()) { fprintf(stderr,"Cannot open AppleSMC\n"); return 1; }
    int adapter = useBattery(-1);
    printf("Adapter control: %d · Lid closed: %d\n",adapter,lidClosed());
    int pause = chargingPause(-1);
    IOServiceClose(smc);
    printf("Pause control: %d\n",pause);
    return adapter < 0 || pause < 0 || level < 0;
}

#include <fcntl.h>
#include <stdbool.h>
#include <time.h>
#include <sys/time.h>

#include "State.h"
#define BASE "/Library/PrivilegedHelperTools/local.docklimit"
#define SOCKET_PATH BASE "/control.sock"
#define FULL_FLAG BASE "/full"
#define STATE_FILE BASE "/policy"
static volatile sig_atomic_t stopping;
static void stop(int sig) { (void)sig; stopping = 1; }
#include "Session.h"

static io_connect_t powerPort;
static void powerEvent(void *context, io_service_t device, natural_t message, void *arg) {
    (void)context; (void)device;
    switch (message) {
        case kIOMessageSystemWillSleep:
            asleep = true;
            if (current.enabled) syncCharge(current);
            IOAllowPowerChange(powerPort,(long)arg);
            break;
        case kIOMessageCanSystemSleep:
            IOAllowPowerChange(powerPort,(long)arg);
            break;
        case kIOMessageSystemWillNotSleep:
        case kIOMessageSystemHasPoweredOn:
            asleep = false;
            if (current.enabled) syncCharge(current);
            break;
    }
}

static struct sockaddr_un address = {.sun_family = AF_UNIX, .sun_path = SOCKET_PATH};
static int serve(uid_t owner) {
    if (geteuid() != 0 || owner < 501 || connectSMC()) return 1;
    signal(SIGTERM,stop);
    signal(SIGINT,stop);
    signal(SIGPIPE,SIG_IGN);
    int fd = socket(AF_UNIX,SOCK_STREAM,0);
    if (fd < 0) return 1;
    unlink(SOCKET_PATH);
    if (bind(fd,(struct sockaddr*)&address,sizeof address) || chmod(SOCKET_PATH,0666) || listen(fd,5)) return 1;
    IONotificationPortRef port = NULL;
    io_object_t notifier = 0;
    powerPort = IORegisterForSystemPower(NULL,&port,powerEvent,&notifier);
    if (!powerPort) return 1;
    CFRunLoopAddSource(CFRunLoopGetCurrent(), IONotificationPortGetRunLoopSource(port), kCFRunLoopDefaultMode);
    if (loadPolicy(STATE_FILE,access(FULL_FLAG,F_OK)==0,&current) != 0) {
        fprintf(stderr,"Invalid charging policy. Releasing controls.\n");
        useBattery(0);
        chargingPause(0);
        return 1;
    }
    if (syncCharge(current)) {
        // Never report a successful start when readback of the selected
        // target failed. Restore normal power and retry through launchd.
        useBattery(0);
        chargingPause(0);
        return 1;
    }
    double next = CFAbsoluteTimeGetCurrent() + 5;
    while (!stopping) {
        CFRunLoopRunInMode(kCFRunLoopDefaultMode,0.15,true);
        struct pollfd input = {.fd=fd, .events=POLLIN};
        int result = poll(&input,1,150);
        if (result > 0 && !stopping) {
            int client = accept(fd,NULL,NULL);
            if (client >= 0) { handle(client,owner); close(client); }
        } else if (result < 0 && errno != EINTR) break;
        if (current.enabled && CFAbsoluteTimeGetCurrent() >= next) {
            if (syncCharge(current)) {
                useBattery(0);
                IOServiceClose(smc);
                if (connectSMC()) break;
            }
            next = CFAbsoluteTimeGetCurrent() + 5;
        }
    }
    if (current.enabled || draining) useBattery(0);
    IODeregisterForSystemPower(&notifier);
    IOServiceClose(powerPort);
    IONotificationPortDestroy(port);
    if (paused) chargingPause(0);
    IOServiceClose(smc);
    close(fd);
    unlink(SOCKET_PATH);
    return stopping ? 0 : 1;
}

int main(int argc, char **argv) {
    if (argc == 3 && !strcmp(argv[1],"service")) {
        char *end;
        unsigned long owner=strtoul(argv[2],&end,10);
        if (*end || owner < 501 || owner > INT32_MAX) return 2;
        return serve((uid_t)owner);
    }
    if (argc == 2 && !strcmp(argv[1],"probe")) return probe();
    char action = 0;
    char request[3] = {0};
    size_t length = 1;
    if (argc == 2) {
        if (!strcmp(argv[1],"on")) action = 'y';
        if (!strcmp(argv[1],"off")) action = 'n';
        if (!strcmp(argv[1],"status")) action = 's';
    }
    if (argc == 3 && strlen(argv[2]) == 2) {
        if (!strcmp(argv[1],"hold")) action = 'h';
        if (!strcmp(argv[1],"drain")) action = 'd';
        memcpy(request+1,argv[2],2);
        length = 3;
    }
    request[0] = action;
    Policy validation = {0};
    if (!action || !parseRequest(request,length,&validation)) { fprintf(stderr,"Usage: dockcharge on | off | status | probe | hold 20-99 | drain 20-99\n"); return 2; }
    signal(SIGPIPE,SIG_IGN);
    int fd = socket(AF_UNIX,SOCK_STREAM,0);
    if (fd < 0 || connect(fd,(struct sockaddr*)&address,sizeof address)) {
        fprintf(stderr,"Open Desk Mode and enable its local charging service first.\n");
        return 1;
    }
    uid_t server;
    gid_t group;
    if (getpeereid(fd,&server,&group) || server != 0 || write(fd,request,length) != (ssize_t)length) return 1;
    char reply[256] = {0};
    struct timeval timeout = {.tv_sec = 4};
    if (setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof timeout)) return 1;
    FILE *response = fdopen(fd,"r");
    if (!response || !fgets(reply,sizeof reply,response)) return 1;
    fclose(response);
    if (reply[0]!='{') { fputs(reply,stderr); return 1; }
    fputs(reply,stdout);
    return 0;
}
