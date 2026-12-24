#ifndef DSH_IOS_JOB_THREADS_H
#define DSH_IOS_JOB_THREADS_H
#include <pthread.h>
#include <stddef.h>
#include <stdint.h>
typedef struct kh_job_threads kh_job_threads;
enum kh_thread_state {
  DSH_THREADS_READY,
  DSH_THREADS_RUNNING,
  DSH_THREADS_FAULT,
  DSH_THREADS_STOPPED
};
// One manager/reaper per kernel. Return values are positive host errno values.
kh_job_threads *kh_job_threads_new(void);
int kh_job_threads_begin(kh_job_threads *, uint64_t id);
int kh_job_threads_spawn(kh_job_threads *, uint64_t id, pthread_t *,
                          void *(*entry)(void *), void *argument);
int kh_job_threads_seal(kh_job_threads *, uint64_t id);
// Zero means all tracked pthread_join calls completed, NOT stream EOF or
// whole-kernel cleanup.
int kh_job_threads_wait(kh_job_threads *, uint64_t id, unsigned timeout_ms);
void kh_job_threads_status(kh_job_threads *, enum kh_thread_state *,
                            size_t *pending);
// A bridge failure after joins (EOF/delivery/reaping) permanently faults this
// same generation too. A stale generation cannot fault a newer job.
int kh_job_threads_fault(kh_job_threads *, uint64_t id);
// Only for quiescent manager shutdown; cannot interrupt a blocked join.
int kh_job_threads_destroy(kh_job_threads *);
// Trusted one-time kernel installation. Never swapped to a second kernel.
int kh_job_threads_install(kh_job_threads *);
int kh_guest_task_start(uint64_t id, pthread_t *, void *(*entry)(void *),
                         void *argument);
#endif
