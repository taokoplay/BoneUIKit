#include "Footprint.h"
#include <mach/mach.h>

static uint64_t readFootprint(int peak) {
    task_vm_info_data_t info = {0};
    mach_msg_type_number_t n = TASK_VM_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &n) != KERN_SUCCESS) return 0;
    if (peak) return n >= TASK_VM_INFO_REV3_COUNT && info.ledger_phys_footprint_peak > 0
        ? (uint64_t)info.ledger_phys_footprint_peak : 0;
    return n >= TASK_VM_INFO_REV1_COUNT ? info.phys_footprint : 0;
}
uint64_t probeFootprint(void) { return readFootprint(0); }
uint64_t probePeakFootprint(void) { return readFootprint(1); }
