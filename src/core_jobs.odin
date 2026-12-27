package slate

import "core:mem"
import "core:sync"
import "core:sys/info"
import "core:thread"

import "log"

// =============================================================================
// Constants & Configuration
// =============================================================================

// 0 automatically selects max(1, logical_core_count - 1)
@(private)
DEFAULT_JOB_WORKER_COUNT :: #config(JOB_WORKER_COUNT, 0)

@(private = "file")
MAX_JOB_WORKERS :: 64

@(private = "file")
INITIAL_JOB_QUEUE_CAPACITY :: 64

@(private = "file")
MAX_STACK_PARALLEL_BATCHES :: 64

// =============================================================================
// Types
// =============================================================================

Job_Priority :: enum {
    Low,
    Normal,
    High,
}

Job_Proc :: #type proc(user_data: rawptr)

Parallel_For_Proc :: #type proc(start_index: int, end_index: int, user_data: rawptr)

// Must not be copied after first use because it holds a mutex and condition variable.
Job_Counter :: struct {
    remaining: int,
    mutex:     sync.Mutex,
    condition: sync.Cond,
}

Job :: struct {
    procedure: Job_Proc,
    user_data: rawptr,
    counter:   ^Job_Counter,
}

@(private = "file")
Job_Ring_Queue :: struct {
    items: []Job,
    head:  int,
    count: int,
}

@(private = "file")
Parallel_Batch_Task :: struct {
    procedure:   Parallel_For_Proc,
    user_data:   rawptr,
    start_index: int,
    end_index:   int,
}

// =============================================================================
// State
// =============================================================================

@(thread_local)
_current_worker_index: int

@(thread_local)
_is_main_thread: bool

@(private = "file")
_job_manager: struct {
    is_initialised:    bool,
    is_shutting_down:  bool,
    allocator:         mem.Allocator,
    workers:           []^thread.Thread,

    // Worker pool queues (protected by queue_mutex)
    queue_mutex:       sync.Mutex,
    work_available:    sync.Cond,
    idle_condition:    sync.Cond,
    queues:            [Job_Priority]Job_Ring_Queue,
    active_job_count:  int,

    // Main-thread deferred callback queue (protected by main_thread_mutex)
    main_thread_mutex: sync.Mutex,
    main_thread_queue: Job_Ring_Queue,
}

// =============================================================================
// Lifecycle & Subsystem Descriptor
// =============================================================================

@(private)
JOBS_SUBSYSTEM :: Subsystem {
    label      = "Jobs",
    init       = jobs_subsystem_init,
    register   = nil,
    pre_step   = jobs_subsystem_pre_step,
    fixed_step = nil,
    step       = nil,
    post_step  = nil,
    shutdown   = jobs_shutdown,
}

@(private = "file")
jobs_subsystem_init :: proc() -> bool {
    return jobs_init(DEFAULT_JOB_WORKER_COUNT)
}

@(private = "file")
jobs_subsystem_pre_step :: proc(delta_time: f32) {
    _ = delta_time
    jobs_flush_main_thread()
}

@(private)
jobs_init :: proc(requested_worker_count: int = DEFAULT_JOB_WORKER_COUNT, allocator := context.allocator) -> bool {
    if _job_manager.is_initialised {
        return true
    }

    _is_main_thread = true
    _current_worker_index = -1

    _job_manager.allocator = allocator
    _job_manager.is_shutting_down = false
    _job_manager.active_job_count = 0

    for priority in Job_Priority {
        job_ring_queue_init(&_job_manager.queues[priority], INITIAL_JOB_QUEUE_CAPACITY, allocator)
    }
    job_ring_queue_init(&_job_manager.main_thread_queue, INITIAL_JOB_QUEUE_CAPACITY, allocator)

    resolved_worker_count := resolve_worker_count(requested_worker_count)
    _job_manager.workers = make([]^thread.Thread, resolved_worker_count, allocator)

    started_worker_count := 0
    for worker_index in 0 ..< resolved_worker_count {
        worker := thread.create(worker_thread_procedure)
        if worker == nil {
            log.errorf("Failed to create worker thread %d", worker_index)
            continue
        }

        worker.init_context = context
        worker.user_index = worker_index
        _job_manager.workers[started_worker_count] = worker
        started_worker_count += 1
        thread.start(worker)
    }

    if started_worker_count < resolved_worker_count {
        log.warnf("Started %d of %d requested job worker threads", started_worker_count, resolved_worker_count)
    }

    // Shrink slice view to only started workers so shutdown never touches nil entries
    if started_worker_count == 0 {
        delete(_job_manager.workers, allocator)
        _job_manager.workers = nil
    } else if started_worker_count != resolved_worker_count {
        trimmed_workers := make([]^thread.Thread, started_worker_count, allocator)
        copy(trimmed_workers, _job_manager.workers[:started_worker_count])
        delete(_job_manager.workers, allocator)
        _job_manager.workers = trimmed_workers
    }

    _job_manager.is_initialised = true
    log.infof("Job system initialised with %d worker thread(s)", started_worker_count)

    return true
}

@(private)
jobs_shutdown :: proc() {
    if !_job_manager.is_initialised {
        return
    }

    sync.mutex_lock(&_job_manager.queue_mutex)
    _job_manager.is_shutting_down = true
    sync.cond_broadcast(&_job_manager.work_available)
    sync.cond_broadcast(&_job_manager.idle_condition)
    sync.mutex_unlock(&_job_manager.queue_mutex)

    for worker in _job_manager.workers {
        if worker != nil {
            thread.join(worker)
            thread.destroy(worker)
        }
    }

    if _job_manager.workers != nil {
        delete(_job_manager.workers, _job_manager.allocator)
        _job_manager.workers = nil
    }

    // Release any unexecuted jobs and unblock any counters attached to them
    for priority in Job_Priority {
        for {
            pending_job, has_job := job_ring_queue_pop(&_job_manager.queues[priority])
            if !has_job {
                break
            }

            if pending_job.counter != nil {
                decrement_job_counter(pending_job.counter)
            }
        }
        job_ring_queue_destroy(&_job_manager.queues[priority], _job_manager.allocator)
    }

    for {
        deferred_job, has_job := job_ring_queue_pop(&_job_manager.main_thread_queue)
        if !has_job {
            break
        }

        if deferred_job.counter != nil {
            decrement_job_counter(deferred_job.counter)
        }
    }
    job_ring_queue_destroy(&_job_manager.main_thread_queue, _job_manager.allocator)

    _job_manager.active_job_count = 0
    _job_manager.is_shutting_down = false
    _job_manager.is_initialised = false
}

// =============================================================================
// Job Submission
// =============================================================================

jobs_submit :: proc(procedure: Job_Proc, user_data: rawptr = nil, counter: ^Job_Counter = nil, priority: Job_Priority = .Normal) -> bool {
    if procedure == nil {
        return false
    }

    if !_job_manager.is_initialised || len(_job_manager.workers) == 0 {
        if counter != nil {
            increment_job_counter(counter, 1)
        }

        procedure(user_data)

        if counter != nil {
            decrement_job_counter(counter)
        }

        return true
    }

    job := Job {
        procedure = procedure,
        user_data = user_data,
        counter   = counter,
    }

    if counter != nil {
        increment_job_counter(counter, 1)
    }

    sync.mutex_lock(&_job_manager.queue_mutex)
    if _job_manager.is_shutting_down {
        sync.mutex_unlock(&_job_manager.queue_mutex)

        if counter != nil {
            decrement_job_counter(counter)
        }

        return false
    }

    job_ring_queue_push(&_job_manager.queues[priority], job, _job_manager.allocator)
    sync.cond_signal(&_job_manager.work_available)
    sync.mutex_unlock(&_job_manager.queue_mutex)

    return true
}

jobs_submit_batch :: proc(jobs: []Job, counter: ^Job_Counter = nil, priority: Job_Priority = .Normal) -> bool {
    if len(jobs) == 0 {
        return true
    }

    valid_job_count := 0
    for job in jobs {
        if job.procedure != nil {
            valid_job_count += 1
        }
    }

    if valid_job_count == 0 {
        return false
    }

    if !_job_manager.is_initialised || len(_job_manager.workers) == 0 {
        if counter != nil {
            increment_job_counter(counter, valid_job_count)
        }

        for job in jobs {
            if job.procedure == nil {
                continue
            }

            if job.counter != nil && job.counter != counter {
                increment_job_counter(job.counter, 1)
            }

            job.procedure(job.user_data)

            if job.counter != nil && job.counter != counter {
                decrement_job_counter(job.counter)
            }

            if counter != nil {
                decrement_job_counter(counter)
            }
        }

        return true
    }

    if counter != nil {
        increment_job_counter(counter, valid_job_count)
    }

    for job in jobs {
        if job.procedure != nil && job.counter != nil && job.counter != counter {
            increment_job_counter(job.counter, 1)
        }
    }

    sync.mutex_lock(&_job_manager.queue_mutex)
    if _job_manager.is_shutting_down {
        sync.mutex_unlock(&_job_manager.queue_mutex)

        for job in jobs {
            if job.procedure != nil && job.counter != nil && job.counter != counter {
                decrement_job_counter(job.counter)
            }
        }

        if counter != nil {
            decrement_job_counter_by(counter, valid_job_count)
        }

        return false
    }

    for job in jobs {
        if job.procedure == nil {
            continue
        }

        queued_job := job
        if queued_job.counter == nil {
            queued_job.counter = counter
        }

        job_ring_queue_push(&_job_manager.queues[priority], queued_job, _job_manager.allocator)
    }

    if valid_job_count == 1 {
        sync.cond_signal(&_job_manager.work_available)
    } else {
        sync.cond_broadcast(&_job_manager.work_available)
    }

    sync.mutex_unlock(&_job_manager.queue_mutex)

    return true
}

// =============================================================================
// Waiting & Synchronisation
// =============================================================================

jobs_wait :: proc(counter: ^Job_Counter) {
    if counter == nil {
        return
    }

    for {
        sync.mutex_lock(&counter.mutex)
        remaining := counter.remaining
        sync.mutex_unlock(&counter.mutex)

        if remaining <= 0 {
            return
        }

        // Help drain pending pool work to avoid stalls and deadlocks on nested waits
        if pending_job, has_job := pop_next_job_for_helper(); has_job {
            execute_job(pending_job, is_worker_thread = false)
            continue
        }

        sync.mutex_lock(&counter.mutex)
        if counter.remaining > 0 {
            sync.cond_wait(&counter.condition, &counter.mutex)
        }
        sync.mutex_unlock(&counter.mutex)
    }
}

jobs_wait_all :: proc() {
    if !_job_manager.is_initialised {
        return
    }

    for {
        if pending_job, has_job := pop_next_job_for_helper(); has_job {
            execute_job(pending_job, is_worker_thread = false)
            continue
        }

        sync.mutex_lock(&_job_manager.queue_mutex)
        if _job_manager.active_job_count == 0 && total_pending_jobs_locked() == 0 {
            sync.mutex_unlock(&_job_manager.queue_mutex)
            return
        }

        if total_pending_jobs_locked() == 0 {
            sync.cond_wait(&_job_manager.idle_condition, &_job_manager.queue_mutex)
        }
        sync.mutex_unlock(&_job_manager.queue_mutex)
    }
}

jobs_counter_get_remaining :: proc(counter: ^Job_Counter) -> int {
    if counter == nil {
        return 0
    }

    sync.mutex_lock(&counter.mutex)
    remaining := counter.remaining
    sync.mutex_unlock(&counter.mutex)

    return remaining
}

jobs_counter_is_done :: #force_inline proc(counter: ^Job_Counter) -> bool {
    return jobs_counter_get_remaining(counter) <= 0
}

// =============================================================================
// Parallel Loop Utility
// =============================================================================

jobs_parallel_for :: proc(item_count: int, procedure: Parallel_For_Proc, user_data: rawptr = nil, batch_size: int = 0, priority: Job_Priority = .High) {
    if item_count <= 0 || procedure == nil {
        return
    }

    worker_count := jobs_get_worker_count()
    if !_job_manager.is_initialised || worker_count == 0 || item_count == 1 {
        procedure(0, item_count, user_data)
        return
    }

    effective_batch_size := batch_size
    if effective_batch_size <= 0 {
        target_batches := max(1, (worker_count + 1) * 4)
        effective_batch_size = max(1, (item_count + target_batches - 1) / target_batches)
    }

    batch_count := (item_count + effective_batch_size - 1) / effective_batch_size
    if batch_count <= 1 {
        procedure(0, item_count, user_data)
        return
    }

    stack_tasks: [MAX_STACK_PARALLEL_BATCHES]Parallel_Batch_Task
    stack_jobs: [MAX_STACK_PARALLEL_BATCHES]Job
    tasks: []Parallel_Batch_Task
    jobs: []Job

    if batch_count <= MAX_STACK_PARALLEL_BATCHES {
        tasks = stack_tasks[:batch_count]
        jobs = stack_jobs[:batch_count]
    } else {
        tasks = make([]Parallel_Batch_Task, batch_count, context.temp_allocator)
        jobs = make([]Job, batch_count, context.temp_allocator)
    }

    counter: Job_Counter
    for batch_index in 0 ..< batch_count {
        start_index := batch_index * effective_batch_size
        end_index := min(start_index + effective_batch_size, item_count)

        tasks[batch_index] = Parallel_Batch_Task {
            procedure   = procedure,
            user_data   = user_data,
            start_index = start_index,
            end_index   = end_index,
        }

        // Safe because jobs_wait(&counter) blocks until all workers finish with tasks and counter
        jobs[batch_index] = Job {
            procedure = execute_parallel_batch,
            user_data = rawptr(&tasks[batch_index]),
            counter   = (^Job_Counter)(rawptr(&counter)),
        }
    }

    // Reserve all batches upfront on the counter before publishing them to workers
    increment_job_counter(&counter, batch_count)

    sync.mutex_lock(&_job_manager.queue_mutex)
    if _job_manager.is_shutting_down {
        sync.mutex_unlock(&_job_manager.queue_mutex)
        decrement_job_counter_by(&counter, batch_count)
        procedure(0, item_count, user_data)
        return
    }

    for job in jobs {
        job_ring_queue_push(&_job_manager.queues[priority], job, _job_manager.allocator)
    }
    sync.cond_broadcast(&_job_manager.work_available)
    sync.mutex_unlock(&_job_manager.queue_mutex)

    jobs_wait(&counter)
}

// =============================================================================
// Main-Thread Callback Queue
// =============================================================================

jobs_submit_main_thread :: proc(procedure: Job_Proc, user_data: rawptr = nil, counter: ^Job_Counter = nil) -> bool {
    if procedure == nil {
        return false
    }

    if !_job_manager.is_initialised {
        if counter != nil {
            increment_job_counter(counter, 1)
        }

        procedure(user_data)

        if counter != nil {
            decrement_job_counter(counter)
        }

        return true
    }

    job := Job {
        procedure = procedure,
        user_data = user_data,
        counter   = counter,
    }

    if counter != nil {
        increment_job_counter(counter, 1)
    }

    sync.mutex_lock(&_job_manager.main_thread_mutex)
    job_ring_queue_push(&_job_manager.main_thread_queue, job, _job_manager.allocator)
    sync.mutex_unlock(&_job_manager.main_thread_mutex)

    return true
}

jobs_flush_main_thread :: proc(maximum_count: int = 0) -> int {
    if !_job_manager.is_initialised {
        return 0
    }

    sync.mutex_lock(&_job_manager.main_thread_mutex)
    flush_limit := _job_manager.main_thread_queue.count
    sync.mutex_unlock(&_job_manager.main_thread_mutex)

    if maximum_count > 0 && maximum_count < flush_limit {
        flush_limit = maximum_count
    }

    executed_count := 0
    for executed_count < flush_limit {
        sync.mutex_lock(&_job_manager.main_thread_mutex)
        deferred_job, has_job := job_ring_queue_pop(&_job_manager.main_thread_queue)
        sync.mutex_unlock(&_job_manager.main_thread_mutex)

        if !has_job {
            break
        }

        if deferred_job.procedure != nil {
            deferred_job.procedure(deferred_job.user_data)
        }

        if deferred_job.counter != nil {
            decrement_job_counter(deferred_job.counter)
        }

        executed_count += 1
    }

    return executed_count
}

// =============================================================================
// Inspection & Thread Identity
// =============================================================================

jobs_get_worker_count :: #force_inline proc() -> int {
    return len(_job_manager.workers)
}

jobs_get_pending_count :: proc() -> int {
    if !_job_manager.is_initialised {
        return 0
    }

    sync.mutex_lock(&_job_manager.queue_mutex)
    pending_count := total_pending_jobs_locked()
    sync.mutex_unlock(&_job_manager.queue_mutex)

    return pending_count
}

jobs_get_active_count :: proc() -> int {
    if !_job_manager.is_initialised {
        return 0
    }

    sync.mutex_lock(&_job_manager.queue_mutex)
    active_count := _job_manager.active_job_count
    sync.mutex_unlock(&_job_manager.queue_mutex)

    return active_count
}

jobs_get_worker_index :: #force_inline proc() -> int {
    return _current_worker_index
}

jobs_is_main_thread :: #force_inline proc() -> bool {
    return _is_main_thread
}

// =============================================================================
// Private Worker & Queue Implementation Helpers
// =============================================================================

@(private = "file")
resolve_worker_count :: proc(requested_worker_count: int) -> int {
    if requested_worker_count > 0 {
        return clamp(requested_worker_count, 1, MAX_JOB_WORKERS)
    }

    if _, logical_cores, cores_ok := info.cpu_core_count(); cores_ok && logical_cores > 0 {
        return clamp(max(1, logical_cores - 1), 1, MAX_JOB_WORKERS)
    }

    return 2
}

@(private = "file")
worker_thread_procedure :: proc(worker: ^thread.Thread) {
    _is_main_thread = false
    _current_worker_index = worker.user_index

    for {
        sync.mutex_lock(&_job_manager.queue_mutex)

        for !_job_manager.is_shutting_down && total_pending_jobs_locked() == 0 {
            sync.cond_wait(&_job_manager.work_available, &_job_manager.queue_mutex)
        }

        if _job_manager.is_shutting_down {
            sync.mutex_unlock(&_job_manager.queue_mutex)
            break
        }

        next_job, has_job := pop_next_job_locked()
        if !has_job {
            sync.mutex_unlock(&_job_manager.queue_mutex)
            continue
        }

        _job_manager.active_job_count += 1
        sync.mutex_unlock(&_job_manager.queue_mutex)

        execute_job(next_job, is_worker_thread = true)
    }
}

@(private = "file")
pop_next_job_for_helper :: proc() -> (Job, bool) {
    sync.mutex_lock(&_job_manager.queue_mutex)
    next_job, has_job := pop_next_job_locked()
    if has_job {
        _job_manager.active_job_count += 1
    }
    sync.mutex_unlock(&_job_manager.queue_mutex)

    return next_job, has_job
}

@(private = "file")
execute_job :: proc(job: Job, is_worker_thread: bool) {
    if job.procedure != nil {
        job.procedure(job.user_data)
    }

    // Only reset temp_allocator on pool workers so helper calls never invalidate caller allocations
    if is_worker_thread {
        free_all(context.temp_allocator)
    }

    // Decrement counter BEFORE active_job_count so jobs_wait_all() cannot outlive a pending counter broadcast
    if job.counter != nil {
        decrement_job_counter(job.counter)
    }

    sync.mutex_lock(&_job_manager.queue_mutex)
    _job_manager.active_job_count -= 1
    if _job_manager.active_job_count == 0 && total_pending_jobs_locked() == 0 {
        sync.cond_broadcast(&_job_manager.idle_condition)
    }
    sync.mutex_unlock(&_job_manager.queue_mutex)
}

@(private = "file")
execute_parallel_batch :: proc(user_data: rawptr) {
    task := (^Parallel_Batch_Task)(user_data)
    if task != nil && task.procedure != nil {
        task.procedure(task.start_index, task.end_index, task.user_data)
    }
}

@(private = "file")
pop_next_job_locked :: #force_inline proc() -> (Job, bool) {
    if job, exists := job_ring_queue_pop(&_job_manager.queues[.High]); exists {
        return job, true
    }

    if job, exists := job_ring_queue_pop(&_job_manager.queues[.Normal]); exists {
        return job, true
    }

    if job, exists := job_ring_queue_pop(&_job_manager.queues[.Low]); exists {
        return job, true
    }

    return {}, false
}

@(private = "file")
total_pending_jobs_locked :: #force_inline proc() -> int {
    return _job_manager.queues[.High].count + _job_manager.queues[.Normal].count + _job_manager.queues[.Low].count
}

@(private = "file")
increment_job_counter :: #force_inline proc(counter: ^Job_Counter, amount: int) {
    sync.mutex_lock(&counter.mutex)
    counter.remaining += amount
    sync.mutex_unlock(&counter.mutex)
}

@(private = "file")
decrement_job_counter_by :: #force_inline proc(counter: ^Job_Counter, amount: int) {
    sync.mutex_lock(&counter.mutex)
    counter.remaining = max(0, counter.remaining - amount)
    if counter.remaining == 0 {
        // Broadcast while holding mutex so a stack-allocated counter cannot be destroyed mid-broadcast
        sync.cond_broadcast(&counter.condition)
    }
    sync.mutex_unlock(&counter.mutex)
}

@(private = "file")
decrement_job_counter :: #force_inline proc(counter: ^Job_Counter) {
    decrement_job_counter_by(counter, 1)
}

@(private = "file")
job_ring_queue_init :: proc(queue: ^Job_Ring_Queue, initial_capacity: int, allocator: mem.Allocator) {
    capacity := INITIAL_JOB_QUEUE_CAPACITY
    for capacity < initial_capacity {
        capacity *= 2
    }

    queue.items = make([]Job, capacity, allocator)
    queue.head = 0
    queue.count = 0
}

@(private = "file")
job_ring_queue_destroy :: proc(queue: ^Job_Ring_Queue, allocator: mem.Allocator) {
    if queue.items != nil {
        delete(queue.items, allocator)
        queue.items = nil
    }

    queue.head = 0
    queue.count = 0
}

@(private = "file")
job_ring_queue_push :: proc(queue: ^Job_Ring_Queue, job: Job, allocator: mem.Allocator) {
    if queue.count == len(queue.items) {
        old_capacity := len(queue.items)
        new_capacity := max(old_capacity * 2, INITIAL_JOB_QUEUE_CAPACITY)
        new_items := make([]Job, new_capacity, allocator)

        first_segment_length := min(queue.count, old_capacity - queue.head)
        copy(new_items[:first_segment_length], queue.items[queue.head:queue.head + first_segment_length])

        second_segment_length := queue.count - first_segment_length
        if second_segment_length > 0 {
            copy(new_items[first_segment_length:queue.count], queue.items[:second_segment_length])
        }

        delete(queue.items, allocator)
        queue.items = new_items
        queue.head = 0
    }

    tail_index := (queue.head + queue.count) & (len(queue.items) - 1)
    queue.items[tail_index] = job
    queue.count += 1
}

@(private = "file")
job_ring_queue_pop :: proc(queue: ^Job_Ring_Queue) -> (job: Job, exists: bool) {
    if queue.count == 0 {
        return {}, false
    }

    job = queue.items[queue.head]
    queue.head = (queue.head + 1) & (len(queue.items) - 1)
    queue.count -= 1

    if queue.count == 0 {
        queue.head = 0
    }

    return job, true
}
