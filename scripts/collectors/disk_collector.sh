#!/bin/bash
# Disk Collector - Collects disk I/O statistics, latency, and filesystem cache behavior
# Part of Level 2: Memory and Disk Analysis

set -e

# Configuration
INTERVAL="${INTERVAL:-1}"
DURATION="${DURATION:-60}"
TARGET_PID="${TARGET_PID:-}"
OUTPUT_DIR="${OUTPUT_DIR:-results/disk}"
TARGET_DEVICE="${TARGET_DEVICE:-}"  # e.g., "sda" - if empty, collect all

# Ensure output directory exists
mkdir -p "$OUTPUT_DIR"

# Timestamp for this collection run
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

echo "[Disk Collector] Starting collection (interval=${INTERVAL}s, duration=${DURATION}s)" >&2
echo "[Disk Collector] Output directory: $OUTPUT_DIR" >&2

# Function to collect iostat data
collect_iostat() {
    echo "[Disk Collector] Starting iostat collection..." >&2
    local output_file="$OUTPUT_DIR/iostat_${TIMESTAMP}.log"
    local count=$((DURATION / INTERVAL))
    
    # -x: extended stats, -z: skip zero activity devices, -t: timestamp
    iostat -xzt "$INTERVAL" "$count" > "$output_file" 2>&1 &
    echo $!
}

# Function to collect per-process I/O stats
collect_pidstat_io() {
    if [ -n "$TARGET_PID" ]; then
        echo "[Disk Collector] Starting pidstat I/O collection for PID $TARGET_PID..." >&2
        local output_file="$OUTPUT_DIR/pidstat_io_${TIMESTAMP}.log"
        local count=$((DURATION / INTERVAL))
        
        pidstat -d -p "$TARGET_PID" "$INTERVAL" "$count" > "$output_file" 2>&1 &
        echo $!
    else
        echo "[Disk Collector] Starting system-wide pidstat I/O collection..." >&2
        local output_file="$OUTPUT_DIR/pidstat_io_${TIMESTAMP}.log"
        local count=$((DURATION / INTERVAL))
        
        pidstat -d "$INTERVAL" "$count" > "$output_file" 2>&1 &
        echo $!
    fi
}

# Function to collect process I/O from /proc
collect_proc_io() {
    if [ -n "$TARGET_PID" ]; then
        echo "[Disk Collector] Starting /proc/$TARGET_PID/io collection..." >&2
        local output_file="$OUTPUT_DIR/proc_io_${TIMESTAMP}.log"
        local end_time=$((SECONDS + DURATION))
        
        (
            echo "timestamp,rchar,wchar,syscr,syscw,read_bytes,write_bytes,cancelled_write_bytes"
            while [ $SECONDS -lt $end_time ]; do
                if [ -f "/proc/$TARGET_PID/io" ]; then
                    local io_data=$(cat /proc/$TARGET_PID/io 2>/dev/null)
                    local rchar=$(echo "$io_data" | grep "^rchar:" | awk '{print $2}')
                    local wchar=$(echo "$io_data" | grep "^wchar:" | awk '{print $2}')
                    local syscr=$(echo "$io_data" | grep "^syscr:" | awk '{print $2}')
                    local syscw=$(echo "$io_data" | grep "^syscw:" | awk '{print $2}')
                    local read_bytes=$(echo "$io_data" | grep "^read_bytes:" | awk '{print $2}')
                    local write_bytes=$(echo "$io_data" | grep "^write_bytes:" | awk '{print $2}')
                    local cancelled=$(echo "$io_data" | grep "^cancelled_write_bytes:" | awk '{print $2}')
                    
                    echo "$(date +%s.%N),${rchar:-0},${wchar:-0},${syscr:-0},${syscw:-0},${read_bytes:-0},${write_bytes:-0},${cancelled:-0}"
                else
                    break
                fi
                sleep "$INTERVAL"
            done
        ) > "$output_file" 2>&1 &
        echo $!
    fi
}

# Function to collect disk stats from /proc/diskstats
collect_diskstats() {
    echo "[Disk Collector] Starting /proc/diskstats collection..." >&2
    local output_file="$OUTPUT_DIR/diskstats_${TIMESTAMP}.log"
    local end_time=$((SECONDS + DURATION))
    
    (
        echo "timestamp,device,reads_completed,reads_merged,sectors_read,time_reading_ms,writes_completed,writes_merged,sectors_written,time_writing_ms,io_in_progress,time_io_ms,weighted_time_io_ms"
        while [ $SECONDS -lt $end_time ]; do
            local ts=$(date +%s.%N)
            while read -r line; do
                # Parse diskstats: major minor name stats...
                local device=$(echo "$line" | awk '{print $3}')
                # Skip partitions (only report whole devices like sda, nvme0n1)
                if [[ "$device" =~ ^(sd[a-z]|nvme[0-9]+n[0-9]+|vd[a-z])$ ]]; then
                    if [ -z "$TARGET_DEVICE" ] || [ "$device" = "$TARGET_DEVICE" ]; then
                        local stats=$(echo "$line" | awk '{print $4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14}')
                        echo "$ts,$device,$(echo $stats | tr ' ' ',')"
                    fi
                fi
            done < /proc/diskstats
            sleep "$INTERVAL"
        done
    ) > "$output_file" 2>&1 &
    echo $!
}

# Function to monitor filesystem cache (page cache) related stats
collect_cache_stats() {
    echo "[Disk Collector] Starting filesystem cache stats collection..." >&2
    local output_file="$OUTPUT_DIR/cache_stats_${TIMESTAMP}.log"
    local end_time=$((SECONDS + DURATION))
    
    (
        echo "timestamp,cached_kb,buffers_kb,dirty_kb,writeback_kb,nr_dirty,nr_writeback"
        while [ $SECONDS -lt $end_time ]; do
            local meminfo=$(cat /proc/meminfo)
            local vmstat=$(cat /proc/vmstat)
            
            local cached=$(echo "$meminfo" | grep "^Cached:" | awk '{print $2}')
            local buffers=$(echo "$meminfo" | grep "^Buffers:" | awk '{print $2}')
            local dirty=$(echo "$meminfo" | grep "^Dirty:" | awk '{print $2}')
            local writeback=$(echo "$meminfo" | grep "^Writeback:" | awk '{print $2}')
            local nr_dirty=$(echo "$vmstat" | grep "^nr_dirty " | awk '{print $2}')
            local nr_writeback=$(echo "$vmstat" | grep "^nr_writeback " | awk '{print $2}')
            
            echo "$(date +%s.%N),${cached:-0},${buffers:-0},${dirty:-0},${writeback:-0},${nr_dirty:-0},${nr_writeback:-0}"
            sleep "$INTERVAL"
        done
    ) > "$output_file" 2>&1 &
    echo $!
}

# Function to collect file descriptors for target process
collect_fd_stats() {
    if [ -n "$TARGET_PID" ]; then
        echo "[Disk Collector] Starting file descriptor collection for PID $TARGET_PID..." >&2
        local output_file="$OUTPUT_DIR/fd_stats_${TIMESTAMP}.log"
        local end_time=$((SECONDS + DURATION))
        
        (
            echo "timestamp,fd_count,fd_limit"
            while [ $SECONDS -lt $end_time ]; do
                if [ -d "/proc/$TARGET_PID/fd" ]; then
                    local fd_count=$(ls /proc/$TARGET_PID/fd 2>/dev/null | wc -l)
                    local fd_limit=$(cat /proc/$TARGET_PID/limits 2>/dev/null | grep "Max open files" | awk '{print $4}')
                    echo "$(date +%s.%N),$fd_count,${fd_limit:-0}"
                else
                    break
                fi
                sleep "$INTERVAL"
            done
        ) > "$output_file" 2>&1 &
        echo $!
    fi
}

# Function to list open files snapshot
collect_lsof_snapshot() {
    if [ -n "$TARGET_PID" ]; then
        echo "[Disk Collector] Collecting lsof snapshot for PID $TARGET_PID..." >&2
        local output_file="$OUTPUT_DIR/lsof_${TIMESTAMP}.log"
        
        (
            echo "=== lsof snapshot at $(date) ==="
            lsof -p "$TARGET_PID" 2>/dev/null || echo "lsof not available or permission denied"
        ) > "$output_file" 2>&1 &
        echo $!
    fi
}

# Function to try iotop (requires root)
collect_iotop() {
    if command -v iotop &> /dev/null; then
        echo "[Disk Collector] Attempting iotop collection..." >&2
        local output_file="$OUTPUT_DIR/iotop_${TIMESTAMP}.log"
        
        (
            # -b: batch mode, -o: only show active I/O, -t: timestamps
            timeout "$DURATION" iotop -b -o -t -d "$INTERVAL" 2>&1 || echo "iotop requires root or permission denied"
        ) > "$output_file" 2>&1 &
        echo $!
    else
        echo "[Disk Collector] iotop not available, skipping" >&2
    fi
}

# Main collection logic
PIDS=()

# Start system-wide collectors
PIDS+=($(collect_iostat))
PIDS+=($(collect_pidstat_io))
PIDS+=($(collect_diskstats))
PIDS+=($(collect_cache_stats))

# Start process-specific collectors if TARGET_PID is set
if [ -n "$TARGET_PID" ]; then
    PIDS+=($(collect_proc_io))
    PIDS+=($(collect_fd_stats))
    PIDS+=($(collect_lsof_snapshot))
fi

# Try to collect iotop (may fail without root)
PIDS+=($(collect_iotop))

echo "[Disk Collector] Started ${#PIDS[@]} background collectors" >&2
echo "[Disk Collector] PIDs: ${PIDS[*]}" >&2

# Wait for all collectors to finish
for pid in "${PIDS[@]}"; do
    if [ -n "$pid" ]; then
        wait "$pid" 2>/dev/null || true
    fi
done

echo "[Disk Collector] Collection complete. Output files:" >&2
ls -la "$OUTPUT_DIR"/*_${TIMESTAMP}.log 2>/dev/null || echo "No output files found"

