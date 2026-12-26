#import "bridge.h"
#import <libproc.h>
#import <mach/mach_time.h>

static size_t OpenFiles(void) {
  int size = proc_pidinfo(getpid(), PROC_PIDLISTFDS, 0, NULL, 0);
  if (size <= 0) return 0;
  NSMutableData *list = [NSMutableData dataWithLength:size + 16 * sizeof(struct proc_fdinfo)];
  int used = proc_pidinfo(getpid(), PROC_PIDLISTFDS, 0, list.mutableBytes, (int)list.length);
  return used > 0 && used < list.length ? used / sizeof(struct proc_fdinfo) : 0;
}

void ShatterOpenBench(void) {
  ShatterRegister(@"bench.sample", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    struct rusage_info_v2 info;
    mach_timebase_info_data_t clock;
    if (proc_pid_rusage(getpid(), RUSAGE_INFO_V2, (rusage_info_t *)&info) || mach_timebase_info(&clock)) {
      *error = ShatterRefusal(@"failed", @"Could not read the resident's resource counters.");
      return nil;
    }
    double load = 0;
    getloadavg(&load, 1);
    double ms = (double)clock.numer / clock.denom / 1000000;
    return @{@"pid":@(getpid()), @"cpu_ms":@((info.ri_user_time + info.ri_system_time) * ms),
             @"interrupt_wakes":@(info.ri_interrupt_wkups), @"package_wakes":@(info.ri_pkg_idle_wkups),
             @"footprint_bytes":@(info.ri_phys_footprint), @"open_files":@(OpenFiles()), @"load":@(load)};
  });
}
