#!/bin/bash
# Memory Collector - Collects memory usage, page faults, and memory mapping data
# Part of Level 2: Memory and Disk Analysis

set -e

# Configuration
INTERVAL="${INTERVAL:-1}"
DURATION="${DURATION:-60}"
TARGET_PID="${TARGET_PID:-}"
OUTPUT_DIR="${OUTPUT_DIR:-results/memory}"

# Ensure output directory exists
mkdir -p "$OUTPUT_DIR"

# Timestamp for this collection run
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

echo "[Memory Collector] Starting collection (interval=${INTERVAL}s, duration=${DURATION}s)" >&2
echo "[Memory Collector] Output directory: $OUTPUT_DIR" >&2

# Function to collect RSS and VSZ over time
collect_rss_timeline() {
    if [ -n "$TARGET_PID" ]; then
        echo "[Memory Collector] Starting RSS/VSZ timeline collection for PID $TARGET_PID..." >&2
        local output_file="$OUTPUT_DIR/rss_timeline_${TIMESTAMP}.log"
        local end_time=$((SECONDS + DURATION))
        
        (
            echo "timestamp,pid,rss_kb,vsz_kb,shared_kb,data_kb"
            while [ $SECONDS -lt $end_time ]; do
                if [ -f "/proc/$TARGET_PID/statm" ]; then
                    local statm=$(cat /proc/$TARGET_PID/statm 2>/dev/null)
                    local page_size=$(getconf PAGE_SIZE)
                    local vsz_pages=$(echo "$statm" | awk '{print $1}')
                    local rss_pages=$(echo "$statm" | awk '{print $2}')
                    local shared_pages=$(echo "$statm" | awk '{print $3}')
                    local data_pages=$(echo "$statm" | awk '{print $6}')
                    
                    local vsz_kb=$((vsz_pages * page_size / 1024))
                    local rss_kb=$((rss_pages * page_size / 1024))
                    local shared_kb=$((shared_pages * page_size / 1024))
                    local data_kb=$((data_pages * page_size / 1024))
                    
                    echo "$(date +%s.%N),$TARGET_PID,$rss_kb,$vsz_kb,$shared_kb,$data_kb"
                else
                    echo "$(date +%s.%N),$TARGET_PID,0,0,0,0"
                    break
                fi
                sleep "$INTERVAL"
            done
        ) > "$output_file" 2>&1 &
        echo $!
    fi
}

# Function to collect page faults over time
collect_pagefaults() {
    if [ -n "$TARGET_PID" ]; then
        echo "[Memory Collector] Starting page fault collection for PID $TARGET_PID..." >&2
        local output_file="$OUTPUT_DIR/pagefaults_${TIMESTAMP}.log"
        local end_time=$((SECONDS + DURATION))
        
        (
            echo "timestamp,minor_faults,major_faults,minor_delta,major_delta"
            local prev_minor=0
            local prev_major=0
            local first=1
            
            while [ $SECONDS -lt $end_time ]; do
                if [ -f "/proc/$TARGET_PID/stat" ]; then
                    local stat=$(cat /proc/$TARGET_PID/stat 2>/dev/null)
                    # Fields: minflt (10), cminflt (11), majflt (12), cmajflt (13)
                    local minor=$(echo "$stat" | awk '{print $10}')
                    local major=$(echo "$stat" | awk '{print $12}')
                    
                    if [ $first -eq 1 ]; then
                        echo "$(date +%s.%N),$minor,$major,0,0"
                        first=0
                    else
                        local minor_delta=$((minor - prev_minor))
                        local major_delta=$((major - prev_major))
                        echo "$(date +%s.%N),$minor,$major,$minor_delta,$major_delta"
                    fi
                    
                    prev_minor=$minor
                    prev_major=$major
                else
                    break
                fi
                sleep "$INTERVAL"
            done
        ) > "$output_file" 2>&1 &
        echo $!
    fi
}

# Function to collect pmap snapshot
collect_pmap() {
    if [ -n "$TARGET_PID" ]; then
        echo "[Memory Collector] Collecting pmap snapshot for PID $TARGET_PID..." >&2
        local output_file="$OUTPUT_DIR/pmap_${TIMESTAMP}.log"
        
        (
            echo "=== pmap -x at $(date) ==="
            pmap -x "$TARGET_PID" 2>/dev/null || echo "Failed to collect pmap"
            echo ""
            echo "=== pmap -XX (extended) at $(date) ==="
            pmap -XX "$TARGET_PID" 2>/dev/null || echo "Failed to collect extended pmap"
        ) > "$output_file" 2>&1 &
        echo $!
    fi
}

# Function to collect smaps data periodically
collect_smaps() {
    if [ -n "$TARGET_PID" ]; then
        echo "[Memory Collector] Starting smaps collection for PID $TARGET_PID..." >&2
        local output_file="$OUTPUT_DIR/smaps_summary_${TIMESTAMP}.log"
        local end_time=$((SECONDS + DURATION))
        
        (
            echo "timestamp,rss_kb,pss_kb,private_clean_kb,private_dirty_kb,shared_clean_kb,shared_dirty_kb,swap_kb"
            while [ $SECONDS -lt $end_time ]; do
                if [ -f "/proc/$TARGET_PID/smaps_rollup" ]; then
                    # Use smaps_rollup for summary (faster than parsing full smaps)
                    local rss=$(grep "^Rss:" /proc/$TARGET_PID/smaps_rollup 2>/dev/null | awk '{print $2}')
                    local pss=$(grep "^Pss:" /proc/$TARGET_PID/smaps_rollup 2>/dev/null | awk '{print $2}')
                    local private_clean=$(grep "^Private_Clean:" /proc/$TARGET_PID/smaps_rollup 2>/dev/null | awk '{print $2}')
                    local private_dirty=$(grep "^Private_Dirty:" /proc/$TARGET_PID/smaps_rollup 2>/dev/null | awk '{print $2}')
                    local shared_clean=$(grep "^Shared_Clean:" /proc/$TARGET_PID/smaps_rollup 2>/dev/null | awk '{print $2}')
                    local shared_dirty=$(grep "^Shared_Dirty:" /proc/$TARGET_PID/smaps_rollup 2>/dev/null | awk '{print $2}')
                    local swap=$(grep "^Swap:" /proc/$TARGET_PID/smaps_rollup 2>/dev/null | awk '{print $2}')
                    
                    echo "$(date +%s.%N),${rss:-0},${pss:-0},${private_clean:-0},${private_dirty:-0},${shared_clean:-0},${shared_dirty:-0},${swap:-0}"
                elif [ -f "/proc/$TARGET_PID/smaps" ]; then
                    # Fallback to parsing smaps
                    local rss=$(grep "^Rss:" /proc/$TARGET_PID/smaps 2>/dev/null | awk '{sum+=$2} END {print sum}')
                    local pss=$(grep "^Pss:" /proc/$TARGET_PID/smaps 2>/dev/null | awk '{sum+=$2} END {print sum}')
                    echo "$(date +%s.%N),${rss:-0},${pss:-0},0,0,0,0,0"
                else
                    break
                fi
                sleep "$INTERVAL"
            done
        ) > "$output_file" 2>&1 &
        echo $!
    fi
}

# Function to collect system-wide memory info
collect_meminfo() {
    echo "[Memory Collector] Starting /proc/meminfo collection..." >&2
    local output_file="$OUTPUT_DIR/meminfo_${TIMESTAMP}.log"
    local end_time=$((SECONDS + DURATION))
    
    (
        echo "timestamp,mem_total_kb,mem_free_kb,mem_available_kb,buffers_kb,cached_kb,swap_total_kb,swap_free_kb,dirty_kb,writeback_kb,active_kb,inactive_kb"
        while [ $SECONDS -lt $end_time ]; do
            local meminfo=$(cat /proc/meminfo)
            local mem_total=$(echo "$meminfo" | grep "^MemTotal:" | awk '{print $2}')
            local mem_free=$(echo "$meminfo" | grep "^MemFree:" | awk '{print $2}')
            local mem_avail=$(echo "$meminfo" | grep "^MemAvailable:" | awk '{print $2}')
            local buffers=$(echo "$meminfo" | grep "^Buffers:" | awk '{print $2}')
            local cached=$(echo "$meminfo" | grep "^Cached:" | awk '{print $2}')
            local swap_total=$(echo "$meminfo" | grep "^SwapTotal:" | awk '{print $2}')
            local swap_free=$(echo "$meminfo" | grep "^SwapFree:" | awk '{print $2}')
            local dirty=$(echo "$meminfo" | grep "^Dirty:" | awk '{print $2}')
            local writeback=$(echo "$meminfo" | grep "^Writeback:" | awk '{print $2}')
            local active=$(echo "$meminfo" | grep "^Active:" | awk '{print $2}')
            local inactive=$(echo "$meminfo" | grep "^Inactive:" | awk '{print $2}')
            
            echo "$(date +%s.%N),$mem_total,$mem_free,$mem_avail,$buffers,$cached,$swap_total,$swap_free,$dirty,$writeback,$active,$inactive"
            sleep "$INTERVAL"
        done
    ) > "$output_file" 2>&1 &
    echo $!
}

# Function to collect page cache behavior
collect_vmstat_memory() {
    echo "[Memory Collector] Starting vmstat memory collection..." >&2
    local output_file="$OUTPUT_DIR/vmstat_memory_${TIMESTAMP}.log"
    local end_time=$((SECONDS + DURATION))
    
    (
        echo "timestamp,pgpgin,pgpgout,pswpin,pswpout,pgfault,pgmajfault"
        local prev_pgpgin=0
        local prev_pgpgout=0
        local prev_pswpin=0
        local prev_pswpout=0
        local prev_pgfault=0
        local prev_pgmajfault=0
        local first=1
        
        while [ $SECONDS -lt $end_time ]; do
            local vmstat=$(cat /proc/vmstat)
            local pgpgin=$(echo "$vmstat" | grep "^pgpgin " | awk '{print $2}')
            local pgpgout=$(echo "$vmstat" | grep "^pgpgout " | awk '{print $2}')
            local pswpin=$(echo "$vmstat" | grep "^pswpin " | awk '{print $2}')
            local pswpout=$(echo "$vmstat" | grep "^pswpout " | awk '{print $2}')
            local pgfault=$(echo "$vmstat" | grep "^pgfault " | awk '{print $2}')
            local pgmajfault=$(echo "$vmstat" | grep "^pgmajfault " | awk '{print $2}')
            
            if [ $first -eq 1 ]; then
                echo "$(date +%s.%N),0,0,0,0,0,0"
                first=0
            else
                echo "$(date +%s.%N),$((pgpgin - prev_pgpgin)),$((pgpgout - prev_pgpgout)),$((pswpin - prev_pswpin)),$((pswpout - prev_pswpout)),$((pgfault - prev_pgfault)),$((pgmajfault - prev_pgmajfault))"
            fi
            
            prev_pgpgin=$pgpgin
            prev_pgpgout=$pgpgout
            prev_pswpin=$pswpin
            prev_pswpout=$pswpout
            prev_pgfault=$pgfault
            prev_pgmajfault=$pgmajfault
            
            sleep "$INTERVAL"
        done
    ) > "$output_file" 2>&1 &
    echo $!
}

# Main collection logic
PIDS=()

# Start system-wide collectors
PIDS+=($(collect_meminfo))
PIDS+=($(collect_vmstat_memory))

# Start process-specific collectors if TARGET_PID is set
if [ -n "$TARGET_PID" ]; then
    PIDS+=($(collect_rss_timeline))
    PIDS+=($(collect_pagefaults))
    PIDS+=($(collect_pmap))
    PIDS+=($(collect_smaps))
else
    echo "[Memory Collector] Warning: No TARGET_PID specified, only collecting system-wide metrics" >&2
fi

echo "[Memory Collector] Started ${#PIDS[@]} background collectors" >&2
echo "[Memory Collector] PIDs: ${PIDS[*]}" >&2

# Wait for all collectors to finish
for pid in "${PIDS[@]}"; do
    if [ -n "$pid" ]; then
        wait "$pid" 2>/dev/null || true
    fi
done

echo "[Memory Collector] Collection complete. Output files:" >&2
ls -la "$OUTPUT_DIR"/*_${TIMESTAMP}.log 2>/dev/null || echo "No output files found"

