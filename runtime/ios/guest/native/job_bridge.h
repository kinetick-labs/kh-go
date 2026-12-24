#ifndef DSH_JOB_BRIDGE_H
#define DSH_JOB_BRIDGE_H
#include <stddef.h>
#include <stdint.h>
struct kh_job_stdio;
struct kh_job_threads;
typedef struct kh_job_bridge kh_job_bridge;
// Data valid only during callback. Copy/enqueue is NOT delivery
// acknowledgement. end_offset is per-stream cumulative byte count, starting at
// zero for each job.
typedef int (*kh_job_output)(void *, int, uint64_t, const void *, size_t);
kh_job_bridge *kh_job_bridge_new(struct kh_job_threads *, uint64_t, int,
                                   struct kh_job_stdio *, kh_job_output,
                                   void *, double (*)(void *), void *);
// Receiver confirms bytes actually delivered. Thread-safe, monotonic; caller
// retains owner until finish succeeds. Never call after destroy.
int kh_job_bridge_ack(kh_job_bridge *, int, uint64_t);
// All guest/output joins + original task reaping + EOF + real ACK, or explicit
// abandoned output. Normal runtime has no deadline; timeout bounds cancellation
// cleanup only in the captured clock domain. Any failure is sticky; never start another kernel/job.
int kh_job_bridge_finish(kh_job_bridge *, unsigned, int *);
int kh_job_bridge_destroy(kh_job_bridge *);
int kh_job_bridge_abandon(kh_job_bridge *);
int kh_job_bridge_abandoned(kh_job_bridge *);
void kh_job_bridge_cancel_requested(kh_job_bridge *);
int kh_job_bridge_stdin_write(kh_job_bridge *, uint64_t, const void *, size_t, size_t *);
int kh_job_bridge_stdin_close(kh_job_bridge *, uint64_t);
#endif
