#!/bin/bash
# Kernel Collector - Collects IRQ, softirq, and kernel-level metrics
# Part of Level 3: Network and Kernel Analysis

set -e

# Configuration
INTERVAL="${INTERVAL:-1}"
DURATION="${DURATION:-60}"
TARGET_PID="${TARGET_PID:-}"
OUTPUT_DIR="${OUTPUT_DIR:-results/kernel}"

# Ensure output directory exists
mkdir -p "$OUTPUT_DIR"

# Timestamp for this collection run
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

echo "[Kernel Collector] Starting collection (interval=${INTERVAL}s, duration=${DURATION}s)" >&2
echo "[Kernel Collector] Output directory: $OUTPUT_DIR" >&2

# Get number of CPUs
NUM_CPUS=$(nproc)

# Function to collect IRQ distribution over time
collect_interrupts() {
    echo "[Kernel Collector] Starting /proc/interrupts collection..." >&2
    local output_file="$OUTPUT_DIR/interrupts_${TIMESTAMP}.log"
    local end_time=$((SECONDS + DURATION))
    
    (
        while [ $SECONDS -lt $end_time ]; do
            echo "=== /proc/interrupts at $(date +%s.%N) ==="
            cat /proc/interrupts
            echo ""
            sleep "$INTERVAL"
        done
    ) > "$output_file" 2>&1 &
    echo $!
}

# Function to collect softirq stats
collect_softirqs() {
    echo "[Kernel Collector] Starting /proc/softirqs collection..." >&2
    local output_file="$OUTPUT_DIR/softirqs_${TIMESTAMP}.log"
    local end_time=$((SECONDS + DURATION))
    
    (
        while [ $SECONDS -lt $end_time ]; do
            echo "=== /proc/softirqs at $(date +%s.%N) ==="
            cat /proc/softirqs
            echo ""
            sleep "$INTERVAL"
        done
    ) > "$output_file" 2>&1 &
    echo $!
}

# Function to collect softirq summary (NET_RX, NET_TX, etc.)
collect_softirq_summary() {
    echo "[Kernel Collector] Starting softirq summary collection..." >&2
    local output_file="$OUTPUT_DIR/softirq_summary_${TIMESTAMP}.log"
    local end_time=$((SECONDS + DURATION))
    
    (
        # Print header
        echo -n "timestamp"
        for type in HI TIMER NET_TX NET_RX BLOCK IRQ_POLL TASKLET SCHED HRTIMER RCU; do
            echo -n ",$type"
        done
        echo ""
        
        # Collect deltas
        local -A prev_values
        local first=1
        
        while [ $SECONDS -lt $end_time ]; do
            local ts=$(date +%s.%N)
            local softirqs=$(cat /proc/softirqs)
            
            # Sum across all CPUs for each softirq type
            local -A curr_values
            for type in HI TIMER NET_TX NET_RX BLOCK IRQ_POLL TASKLET SCHED HRTIMER RCU; do
                local sum=$(echo "$softirqs" | grep "^${type}:" | awk '{sum=0; for(i=2;i<=NF;i++) sum+=$i; print sum}')
                curr_values[$type]=${sum:-0}
            done
            
            if [ $first -eq 1 ]; then
                echo -n "$ts"
                for type in HI TIMER NET_TX NET_RX BLOCK IRQ_POLL TASKLET SCHED HRTIMER RCU; do
                    echo -n ",0"
                done
                echo ""
                first=0
            else
                echo -n "$ts"
                for type in HI TIMER NET_TX NET_RX BLOCK IRQ_POLL TASKLET SCHED HRTIMER RCU; do
                    local delta=$((${curr_values[$type]} - ${prev_values[$type]:-0}))
                    echo -n ",$delta"
                done
                echo ""
            fi
            
            # Save current as previous
            for type in HI TIMER NET_TX NET_RX BLOCK IRQ_POLL TASKLET SCHED HRTIMER RCU; do
                prev_values[$type]=${curr_values[$type]}
            done
            
            sleep "$INTERVAL"
        done
    ) > "$output_file" 2>&1 &
    echo $!
}

# Function to check ksoftirqd CPU usage
collect_ksoftirqd() {
    echo "[Kernel Collector] Starting ksoftirqd monitoring..." >&2
    local output_file="$OUTPUT_DIR/ksoftirqd_${TIMESTAMP}.log"
    local end_time=$((SECONDS + DURATION))
    
    (
        echo "timestamp,cpu,pid,cpu_percent,command"
        while [ $SECONDS -lt $end_time ]; do
            local ts=$(date +%s.%N)
            ps -eo pid,pcpu,comm | grep ksoftirqd | while read -r pid cpu comm; do
                local cpu_num=$(echo "$comm" | grep -o '[0-9]*')
                echo "$ts,$cpu_num,$pid,$cpu,$comm"
            done
            sleep "$INTERVAL"
        done
    ) > "$output_file" 2>&1 &
    echo $!
}

# Function to collect kernel scheduling stats
collect_schedstat() {
    echo "[Kernel Collector] Starting schedstat collection..." >&2
    local output_file="$OUTPUT_DIR/schedstat_${TIMESTAMP}.log"
    local end_time=$((SECONDS + DURATION))
    
    (
        while [ $SECONDS -lt $end_time ]; do
            echo "=== /proc/schedstat at $(date +%s.%N) ==="
            cat /proc/schedstat 2>/dev/null || echo "schedstat not available"
            echo ""
            sleep "$INTERVAL"
        done
    ) > "$output_file" 2>&1 &
    echo $!
}

# Function to collect process scheduling info
collect_proc_sched() {
    if [ -n "$TARGET_PID" ]; then
        echo "[Kernel Collector] Starting /proc/$TARGET_PID/sched collection..." >&2
        local output_file="$OUTPUT_DIR/proc_sched_${TIMESTAMP}.log"
        local end_time=$((SECONDS + DURATION))
        
        (
            while [ $SECONDS -lt $end_time ]; do
                if [ -f "/proc/$TARGET_PID/sched" ]; then
                    echo "=== /proc/$TARGET_PID/sched at $(date +%s.%N) ==="
                    cat /proc/$TARGET_PID/sched 2>/dev/null
                    echo ""
                else
                    echo "Process $TARGET_PID not found"
                    break
                fi
                sleep "$INTERVAL"
            done
        ) > "$output_file" 2>&1 &
        echo $!
    fi
}

# Function to collect timer/delay accounting
collect_delay_accounting() {
    if [ -n "$TARGET_PID" ]; then
        echo "[Kernel Collector] Attempting delay accounting for PID $TARGET_PID..." >&2
        local output_file="$OUTPUT_DIR/delay_${TIMESTAMP}.log"
        
        (
            # Try to read delay accounting stats if available
            if [ -f "/proc/$TARGET_PID/stat" ]; then
                echo "=== Process scheduling delays ==="
                cat /proc/$TARGET_PID/schedstat 2>/dev/null || echo "schedstat not available for process"
            fi
        ) > "$output_file" 2>&1 &
        echo $!
    fi
}

# Function to collect kernel time stats per CPU
collect_cpu_time_breakdown() {
    echo "[Kernel Collector] Starting CPU time breakdown collection..." >&2
    local output_file="$OUTPUT_DIR/cpu_time_breakdown_${TIMESTAMP}.log"
    local end_time=$((SECONDS + DURATION))
    
    (
        echo "timestamp,cpu,user,nice,system,idle,iowait,irq,softirq,steal"
        local -A prev_values
        local first=1
        
        while [ $SECONDS -lt $end_time ]; do
            local ts=$(date +%s.%N)
            
            while read -r line; do
                if [[ "$line" =~ ^cpu[0-9]+ ]]; then
                    local cpu=$(echo "$line" | awk '{print $1}')
                    local user=$(echo "$line" | awk '{print $2}')
                    local nice=$(echo "$line" | awk '{print $3}')
                    local system=$(echo "$line" | awk '{print $4}')
                    local idle=$(echo "$line" | awk '{print $5}')
                    local iowait=$(echo "$line" | awk '{print $6}')
                    local irq=$(echo "$line" | awk '{print $7}')
                    local softirq=$(echo "$line" | awk '{print $8}')
                    local steal=$(echo "$line" | awk '{print $9}')
                    
                    if [ $first -eq 0 ]; then
                        local key="${cpu}"
                        local prev_user=${prev_values["${key}_user"]:-0}
                        local prev_nice=${prev_values["${key}_nice"]:-0}
                        local prev_system=${prev_values["${key}_system"]:-0}
                        local prev_idle=${prev_values["${key}_idle"]:-0}
                        local prev_iowait=${prev_values["${key}_iowait"]:-0}
                        local prev_irq=${prev_values["${key}_irq"]:-0}
                        local prev_softirq=${prev_values["${key}_softirq"]:-0}
                        local prev_steal=${prev_values["${key}_steal"]:-0}
                        
                        echo "$ts,$cpu,$((user-prev_user)),$((nice-prev_nice)),$((system-prev_system)),$((idle-prev_idle)),$((iowait-prev_iowait)),$((irq-prev_irq)),$((softirq-prev_softirq)),$((steal-prev_steal))"
                    fi
                    
                    prev_values["${cpu}_user"]=$user
                    prev_values["${cpu}_nice"]=$nice
                    prev_values["${cpu}_system"]=$system
                    prev_values["${cpu}_idle"]=$idle
                    prev_values["${cpu}_iowait"]=$iowait
                    prev_values["${cpu}_irq"]=$irq
                    prev_values["${cpu}_softirq"]=$softirq
                    prev_values["${cpu}_steal"]=$steal
                fi
            done < /proc/stat
            
            first=0
            sleep "$INTERVAL"
        done
    ) > "$output_file" 2>&1 &
    echo $!
}

# Function to collect system calls stats (requires perf)
collect_syscall_stats() {
    if [ -n "$TARGET_PID" ] && command -v perf &> /dev/null; then
        echo "[Kernel Collector] Attempting syscall stats collection..." >&2
        local output_file="$OUTPUT_DIR/syscall_stats_${TIMESTAMP}.log"
        
        # Use --signal=INT because perf trace outputs summary on SIGINT, not SIGTERM
        (
            timeout --signal=INT "$DURATION" perf trace -p "$TARGET_PID" -s 2>&1 || echo "perf trace not available or permission denied"
        ) > "$output_file" 2>&1 &
        echo $!
    fi
}

# Function to collect kernel messages
collect_dmesg() {
    echo "[Kernel Collector] Collecting kernel messages..." >&2
    local output_file="$OUTPUT_DIR/dmesg_${TIMESTAMP}.log"
    
    (
        echo "=== dmesg at $(date) ==="
        dmesg -T 2>/dev/null | tail -500 || dmesg | tail -500 || echo "dmesg not available"
    ) > "$output_file" 2>&1 &
    echo $!
}

# Main collection logic
PIDS=()

# Start collectors
PIDS+=($(collect_interrupts))
PIDS+=($(collect_softirqs))
PIDS+=($(collect_softirq_summary))
PIDS+=($(collect_ksoftirqd))
PIDS+=($(collect_schedstat))
PIDS+=($(collect_cpu_time_breakdown))
PIDS+=($(collect_dmesg))

# Process-specific collectors
if [ -n "$TARGET_PID" ]; then
    PIDS+=($(collect_proc_sched))
    PIDS+=($(collect_delay_accounting))
    PIDS+=($(collect_syscall_stats))
fi

echo "[Kernel Collector] Started ${#PIDS[@]} background collectors" >&2
echo "[Kernel Collector] PIDs: ${PIDS[*]}" >&2

# Wait for all collectors to finish
for pid in "${PIDS[@]}"; do
    if [ -n "$pid" ]; then
        wait "$pid" 2>/dev/null || true
    fi
done

echo "[Kernel Collector] Collection complete. Output files:" >&2
ls -la "$OUTPUT_DIR"/*_${TIMESTAMP}.log 2>/dev/null || echo "No output files found"

