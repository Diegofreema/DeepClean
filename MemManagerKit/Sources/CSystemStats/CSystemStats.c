#include "CSystemStats.h"

#include <mach/mach.h>
#include <sys/sysctl.h>
#include <sys/types.h>
#include <string.h>
#include <stdlib.h>
#include <libproc.h>

static uint64_t cs_sysctl_u64(const char *name) {
    uint64_t value = 0;
    size_t len = sizeof(value);
    if (sysctlbyname(name, &value, &len, NULL, 0) != 0) {
        return 0;
    }
    return value;
}

cs_memory_snapshot_t cs_read_memory(void) {
    cs_memory_snapshot_t s;
    memset(&s, 0, sizeof(s));

    host_t host = mach_host_self();

    vm_size_t page_size = 0;
    if (host_page_size(host, &page_size) == KERN_SUCCESS) {
        s.page_size = (uint64_t)page_size;
    }

    vm_statistics64_data_t vm;
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
    kern_return_t kr = host_statistics64(host, HOST_VM_INFO64,
                                         (host_info64_t)&vm, &count);
    if (kr == KERN_SUCCESS) {
        s.ok = 1;
        s.free_count = vm.free_count;
        s.active_count = vm.active_count;
        s.inactive_count = vm.inactive_count;
        s.wire_count = vm.wire_count;
        s.speculative_count = vm.speculative_count;
        s.compressor_page_count = vm.compressor_page_count;
        s.uncompressed_pages = vm.total_uncompressed_pages_in_compressor;
        s.purgeable_count = vm.purgeable_count;
        s.internal_page_count = vm.internal_page_count;
        s.external_page_count = vm.external_page_count;
    }

    /* Release the send right returned by mach_host_self(). */
    mach_port_deallocate(mach_task_self(), host);

    s.total_memory = cs_sysctl_u64("hw.memsize");

    struct xsw_usage sw;
    size_t sw_len = sizeof(sw);
    if (sysctlbyname("vm.swapusage", &sw, &sw_len, NULL, 0) == 0) {
        s.swap_total = sw.xsu_total;
        s.swap_used = sw.xsu_used;
        s.swap_encrypted = sw.xsu_encrypted ? 1 : 0;
    }

    int level = 0;
    size_t level_len = sizeof(level);
    if (sysctlbyname("kern.memorystatus_vm_pressure_level",
                     &level, &level_len, NULL, 0) == 0) {
        s.pressure_level = level;
    }

    return s;
}

int cs_list_processes(cs_proc_info_t *out, int capacity) {
    if (out == NULL || capacity <= 0) {
        return 0;
    }

    int buf_bytes = proc_listpids(PROC_ALL_PIDS, 0, NULL, 0);
    if (buf_bytes <= 0) {
        return 0;
    }

    int pid_cap = buf_bytes / (int)sizeof(pid_t);
    pid_t *pids = calloc((size_t)pid_cap, sizeof(pid_t));
    if (pids == NULL) {
        return 0;
    }

    int got_bytes = proc_listpids(PROC_ALL_PIDS, 0, pids, buf_bytes);
    int pid_count = got_bytes / (int)sizeof(pid_t);

    int n = 0;
    for (int i = 0; i < pid_count && n < capacity; i++) {
        pid_t pid = pids[i];
        if (pid <= 0) {
            continue;
        }

        struct rusage_info_v4 ri;
        /* Fails for processes owned by other users without privilege; skip those. */
        if (proc_pid_rusage(pid, RUSAGE_INFO_V4, (rusage_info_t *)&ri) != 0) {
            continue;
        }

        cs_proc_info_t info;
        info.pid = pid;
        info.phys_footprint = ri.ri_phys_footprint;
        info.cpu_time = ri.ri_user_time + ri.ri_system_time;
        info.interrupt_wkups = ri.ri_interrupt_wkups;
        info.idle_wkups = ri.ri_pkg_idle_wkups;
        info.diskio_read = ri.ri_diskio_bytesread;
        info.diskio_written = ri.ri_diskio_byteswritten;
        info.cpu_qos_default = ri.ri_cpu_time_qos_default;
        info.cpu_qos_maintenance = ri.ri_cpu_time_qos_maintenance;
        info.cpu_qos_background = ri.ri_cpu_time_qos_background;
        info.cpu_qos_utility = ri.ri_cpu_time_qos_utility;
        info.cpu_qos_legacy = ri.ri_cpu_time_qos_legacy;
        info.cpu_qos_user_initiated = ri.ri_cpu_time_qos_user_initiated;
        info.cpu_qos_user_interactive = ri.ri_cpu_time_qos_user_interactive;
        info.name[0] = '\0';
        proc_name(pid, info.name, (uint32_t)sizeof(info.name));
        out[n++] = info;
    }

    free(pids);
    return n;
}

int cs_read_cpu_ticks(cs_cpu_ticks_t *out, int capacity) {
    if (out == NULL || capacity <= 0) {
        return 0;
    }

    host_t host = mach_host_self();

    natural_t cpu_count = 0;
    processor_info_array_t info = NULL;
    mach_msg_type_number_t info_count = 0;
    kern_return_t kr = host_processor_info(host, PROCESSOR_CPU_LOAD_INFO,
                                           &cpu_count, &info, &info_count);
    mach_port_deallocate(mach_task_self(), host);
    if (kr != KERN_SUCCESS) {
        return 0;
    }

    processor_cpu_load_info_t loads = (processor_cpu_load_info_t)info;
    int n = 0;
    for (natural_t i = 0; i < cpu_count && n < capacity; i++) {
        out[n].user   = loads[i].cpu_ticks[CPU_STATE_USER];
        out[n].system = loads[i].cpu_ticks[CPU_STATE_SYSTEM];
        out[n].idle   = loads[i].cpu_ticks[CPU_STATE_IDLE];
        out[n].nice   = loads[i].cpu_ticks[CPU_STATE_NICE];
        n++;
    }

    /* host_processor_info allocates the array in our address space; free it. */
    vm_deallocate(mach_task_self(), (vm_address_t)info,
                  (vm_size_t)info_count * sizeof(integer_t));
    return n;
}
