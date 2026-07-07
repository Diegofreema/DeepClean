#ifndef CSYSTEMSTATS_H
#define CSYSTEMSTATS_H

#include <stdint.h>

/*
 * One immutable snapshot of system memory state.
 *
 * Page-count fields are RAW PAGE COUNTS (multiply by `page_size` for bytes).
 * Byte-valued fields (total_memory, swap_*) are already in bytes.
 *
 * Sources for the underlying interfaces:
 *   - host_statistics64(HOST_VM_INFO64) -> vm_statistics64_data_t   (same as `vm_stat`)
 *   - sysctl hw.memsize / vm.swapusage / kern.memorystatus_vm_pressure_level
 */
typedef struct {
    uint64_t page_size;              /* bytes per VM page */

    uint64_t free_count;             /* immediately available */
    uint64_t active_count;           /* mapped, recently used */
    uint64_t inactive_count;         /* resident, reclaimable */
    uint64_t wire_count;             /* never paged out */
    uint64_t speculative_count;      /* speculatively read-ahead */
    uint64_t compressor_page_count;  /* pages held by the memory compressor */
    uint64_t uncompressed_pages;     /* logical pages currently in the compressor */
    uint64_t purgeable_count;        /* volatile, discardable */
    uint64_t internal_page_count;    /* anonymous (app) memory */
    uint64_t external_page_count;    /* file-backed (cached files) */

    uint64_t total_memory;           /* hw.memsize, bytes */
    uint64_t swap_total;             /* vm.swapusage total, bytes */
    uint64_t swap_used;              /* vm.swapusage used, bytes */
    int32_t  swap_encrypted;         /* 1 = swap is encrypted (macOS default) */

    int32_t  pressure_level;         /* 1 normal, 2 warn, 4 critical, 0 unknown */
    int32_t  ok;                     /* 1 = host_statistics64 succeeded */
} cs_memory_snapshot_t;

/* Read a single memory snapshot. Cheap; safe to poll on a timer. */
cs_memory_snapshot_t cs_read_memory(void);

/* Per-process memory footprint plus the cumulative counters that feed an energy estimate.
 * Counters are monotonic since process start; sample twice and diff to get per-interval use.
 * All from proc_pid_rusage(RUSAGE_INFO_V4) — same-user processes only, no root needed. */
typedef struct {
    int32_t  pid;
    uint64_t phys_footprint;   /* ri_phys_footprint == Activity Monitor "Memory" */
    uint64_t cpu_time;         /* ri_user_time + ri_system_time (mach ticks; == ns on Intel) */
    uint64_t interrupt_wkups;  /* ri_interrupt_wkups */
    uint64_t idle_wkups;       /* ri_pkg_idle_wkups */
    uint64_t diskio_read;      /* ri_diskio_bytesread */
    uint64_t diskio_written;   /* ri_diskio_byteswritten */
    /* Per-QoS CPU time (ns), for Activity Monitor's QoS-weighted energy term. Sums to ~cpu_time. */
    uint64_t cpu_qos_default;
    uint64_t cpu_qos_maintenance;
    uint64_t cpu_qos_background;
    uint64_t cpu_qos_utility;
    uint64_t cpu_qos_legacy;
    uint64_t cpu_qos_user_initiated;
    uint64_t cpu_qos_user_interactive;
    char     name[256];
} cs_proc_info_t;

/*
 * Fill up to `capacity` entries with the memory footprint of every readable process
 * (same-user processes; others are skipped). Returns the number written, unsorted.
 */
int cs_list_processes(cs_proc_info_t *out, int capacity);

/*
 * Cumulative scheduler ticks for one CPU core, from
 * host_processor_info(PROCESSOR_CPU_LOAD_INFO). Usage % is computed from the
 * DELTA between two reads: busy/(busy+idle).
 */
typedef struct {
    uint64_t user;
    uint64_t system;
    uint64_t idle;
    uint64_t nice;
} cs_cpu_ticks_t;

/*
 * Fill up to `capacity` entries with per-core cumulative ticks.
 * Returns the number of cores written (0 on failure).
 */
int cs_read_cpu_ticks(cs_cpu_ticks_t *out, int capacity);

#endif /* CSYSTEMSTATS_H */
