#!/bin/bash
# CPU Collector - Collects CPU utilization, thread activity, and system metrics
# Part of Level 1: Basic System Analysis

set -e

# Configuration
INTERVAL="${INTERVAL:-1}"
DURATION="${DURATION:-60}"
TARGET_PID="${TARGET_PID:-}"
OUTPUT_DIR="${OUTPUT_DIR:-results/cpu}"

# Ensure output directory exists
mkdir -p "$OUTPUT_DIR"

# Timestamp for this collection run
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

echo "[CPU Collector] Starting collection (interval=${INTERVAL}s, duration=${DURATION}s)" >&2
echo "[CPU Collector] Output directory: $OUTPUT_DIR" >&2

# Function to collect mpstat data (per-core CPU stats)
collect_mpstat() {
    echo "[CPU Collector] Starting mpstat collection..." >&2
    local count=$((DURATION / INTERVAL))
    mpstat -P ALL "$INTERVAL" "$count" > "$OUTPUT_DIR/mpstat_${TIMESTAMP}.log" 2>&1 &
    echo $!
}

# Function to collect vmstat data (context switches, run queue)
collect_vmstat() {
    echo "[CPU Collector] Starting vmstat collection..." >&2
    local count=$((DURATION / INTERVAL))
    vmstat "$INTERVAL" "$count" > "$OUTPUT_DIR/vmstat_${TIMESTAMP}.log" 2>&1 &
    echo $!
}

# Function to collect pidstat data (per-thread stats for target process)
collect_pidstat() {
    if [ -n "$TARGET_PID" ]; then
        echo "[CPU Collector] Starting pidstat collection for PID $TARGET_PID..." >&2
        local count=$((DURATION / INTERVAL))
        pidstat -t -p "$TARGET_PID" "$INTERVAL" "$count" > "$OUTPUT_DIR/pidstat_${TIMESTAMP}.log" 2>&1 &
        echo $!
    else
        echo "[CPU Collector] No TARGET_PID specified, collecting system-wide pidstat..." >&2
        local count=$((DURATION / INTERVAL))
        pidstat -t "$INTERVAL" "$count" > "$OUTPUT_DIR/pidstat_${TIMESTAMP}.log" 2>&1 &
        echo $!
    fi
}

# Function to collect process-specific CPU stats from /proc
collect_proc_stat() {
    if [ -n "$TARGET_PID" ]; then
        echo "[CPU Collector] Starting /proc/$TARGET_PID/stat collection..." >&2
        local output_file="$OUTPUT_DIR/proc_stat_${TIMESTAMP}.log"
        local end_time=$((SECONDS + DURATION))
        
        (
            while [ $SECONDS -lt $end_time ]; do
                if [ -f "/proc/$TARGET_PID/stat" ]; then
                    echo "$(date +%s.%N) $(cat /proc/$TARGET_PID/stat)"
                else
                    echo "$(date +%s.%N) PROCESS_NOT_FOUND"
                    break
                fi
                sleep "$INTERVAL"
            done
        ) > "$output_file" 2>&1 &
        echo $!
    fi
}

# Function to collect thread count over time
collect_thread_count() {
    if [ -n "$TARGET_PID" ]; then
        echo "[CPU Collector] Starting thread count collection..." >&2
        local output_file="$OUTPUT_DIR/thread_count_${TIMESTAMP}.log"
        local end_time=$((SECONDS + DURATION))
        
        (
            echo "timestamp,thread_count"
            while [ $SECONDS -lt $end_time ]; do
                if [ -d "/proc/$TARGET_PID/task" ]; then
                    local count=$(ls /proc/$TARGET_PID/task 2>/dev/null | wc -l)
                    echo "$(date +%s.%N),$count"
                else
                    echo "$(date +%s.%N),0"
                    break
                fi
                sleep "$INTERVAL"
            done
        ) > "$output_file" 2>&1 &
        echo $!
    fi
}

# Function to collect context switches for target process
collect_context_switches() {
    if [ -n "$TARGET_PID" ]; then
        echo "[CPU Collector] Starting context switch collection..." >&2
        local output_file="$OUTPUT_DIR/context_switches_${TIMESTAMP}.log"
        local end_time=$((SECONDS + DURATION))
        
        (
            echo "timestamp,voluntary_ctxt_switches,nonvoluntary_ctxt_switches"
            while [ $SECONDS -lt $end_time ]; do
                if [ -f "/proc/$TARGET_PID/status" ]; then
                    local vol=$(grep voluntary_ctxt_switches /proc/$TARGET_PID/status 2>/dev/null | awk '{print $2}')
                    local nonvol=$(grep nonvoluntary_ctxt_switches /proc/$TARGET_PID/status 2>/dev/null | awk '{print $2}')
                    echo "$(date +%s.%N),${vol:-0},${nonvol:-0}"
                else
                    break
                fi
                sleep "$INTERVAL"
            done
        ) > "$output_file" 2>&1 &
        echo $!
    fi
}

# Function to try perf stat (optional, may require permissions)
collect_perf_stat() {
    if command -v perf &> /dev/null && [ -n "$TARGET_PID" ]; then
        echo "[CPU Collector] Attempting perf stat collection..." >&2
        local output_file="$OUTPUT_DIR/perf_stat_${TIMESTAMP}.log"
        local duration_ms=$((DURATION * 1000))
        
        # Try to run perf stat, but don't fail if it doesn't work.
        # timeout returns 124 after sending SIGINT, which is expected, so treat it as success.
        (
            set +e
            local status=0

            if perf stat --help 2>/dev/null | grep -q -- '--timeout'; then
                perf stat --timeout "$duration_ms" -p "$TARGET_PID" \
                    -e cycles,instructions,cache-misses,cache-references,context-switches \
                    2>&1
                status=$?
            else
                timeout --signal=INT "$DURATION" perf stat -p "$TARGET_PID" \
                    -e cycles,instructions,cache-misses,cache-references,context-switches \
                    2>&1
                status=$?
                if [ $status -eq 124 ]; then
                    status=0
                fi
            fi

            if [ $status -ne 0 ]; then
                echo "perf stat not available or permission denied"
            fi
        ) > "$output_file" 2>&1 &
        echo $!
    else
        echo "[CPU Collector] perf not available or no TARGET_PID, skipping perf stat" >&2
    fi
}

# Collect system load average periodically
collect_loadavg() {
    echo "[CPU Collector] Starting load average collection..." >&2
    local output_file="$OUTPUT_DIR/loadavg_${TIMESTAMP}.log"
    local end_time=$((SECONDS + DURATION))
    
    (
        echo "timestamp,load1,load5,load15,running_procs,total_procs"
        while [ $SECONDS -lt $end_time ]; do
            local loadavg=$(cat /proc/loadavg)
            local load1=$(echo "$loadavg" | awk '{print $1}')
            local load5=$(echo "$loadavg" | awk '{print $2}')
            local load15=$(echo "$loadavg" | awk '{print $3}')
            local procs=$(echo "$loadavg" | awk '{print $4}')
            local running=$(echo "$procs" | cut -d'/' -f1)
            local total=$(echo "$procs" | cut -d'/' -f2)
            echo "$(date +%s.%N),$load1,$load5,$load15,$running,$total"
            sleep "$INTERVAL"
        done
    ) > "$output_file" 2>&1 &
    echo $!
}

# Main collection logic
PIDS=()

# Start all collectors
PIDS+=($(collect_mpstat))
PIDS+=($(collect_vmstat))
PIDS+=($(collect_pidstat))
PIDS+=($(collect_loadavg))

if [ -n "$TARGET_PID" ]; then
    PIDS+=($(collect_proc_stat))
    PIDS+=($(collect_thread_count))
    PIDS+=($(collect_context_switches))
    PIDS+=($(collect_perf_stat))
fi

echo "[CPU Collector] Started ${#PIDS[@]} background collectors" >&2
echo "[CPU Collector] PIDs: ${PIDS[*]}" >&2

# Wait for all collectors to finish
for pid in "${PIDS[@]}"; do
    if [ -n "$pid" ]; then
        wait "$pid" 2>/dev/null || true
    fi
done

echo "[CPU Collector] Collection complete. Output files:" >&2
ls -la "$OUTPUT_DIR"/*_${TIMESTAMP}.log 2>/dev/null || echo "No output files found"
