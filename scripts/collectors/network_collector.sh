#!/bin/bash
# Network Collector - Collects TCP/network statistics, connections, and NIC metrics
# Part of Level 3: Network and Kernel Analysis

set -e

# Configuration
INTERVAL="${INTERVAL:-1}"
DURATION="${DURATION:-60}"
TARGET_PID="${TARGET_PID:-}"
OUTPUT_DIR="${OUTPUT_DIR:-results/network}"
TARGET_IFACE="${TARGET_IFACE:-}"  # e.g., "eth0" - if empty, collect all

# Ensure output directory exists
mkdir -p "$OUTPUT_DIR"

# Timestamp for this collection run
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

echo "[Network Collector] Starting collection (interval=${INTERVAL}s, duration=${DURATION}s)" >&2
echo "[Network Collector] Output directory: $OUTPUT_DIR" >&2

# Detect default interface if not specified
if [ -z "$TARGET_IFACE" ]; then
    TARGET_IFACE=$(ip route | grep default | awk '{print $5}' | head -1)
    echo "[Network Collector] Auto-detected interface: $TARGET_IFACE" >&2
fi

# Function to collect TCP connection states
collect_tcp_connections() {
    echo "[Network Collector] Starting TCP connection state collection..." >&2
    local output_file="$OUTPUT_DIR/tcp_connections_${TIMESTAMP}.log"
    local end_time=$((SECONDS + DURATION))
    
    (
        echo "timestamp,established,syn_sent,syn_recv,fin_wait1,fin_wait2,time_wait,close,close_wait,last_ack,listen,closing,total"
        while [ $SECONDS -lt $end_time ]; do
            local ss_output=$(ss -tan 2>/dev/null)
            # Use grep -c but handle exit code separately to avoid "0\n0" from || echo 0
            local estab; estab=$(echo "$ss_output" | grep -c "ESTAB") || estab=0
            local syn_sent; syn_sent=$(echo "$ss_output" | grep -c "SYN-SENT") || syn_sent=0
            local syn_recv; syn_recv=$(echo "$ss_output" | grep -c "SYN-RECV") || syn_recv=0
            local fin_wait1; fin_wait1=$(echo "$ss_output" | grep -c "FIN-WAIT-1") || fin_wait1=0
            local fin_wait2; fin_wait2=$(echo "$ss_output" | grep -c "FIN-WAIT-2") || fin_wait2=0
            local time_wait; time_wait=$(echo "$ss_output" | grep -c "TIME-WAIT") || time_wait=0
            local close; close=$(echo "$ss_output" | grep -c "CLOSE$") || close=0
            local close_wait; close_wait=$(echo "$ss_output" | grep -c "CLOSE-WAIT") || close_wait=0
            local last_ack; last_ack=$(echo "$ss_output" | grep -c "LAST-ACK") || last_ack=0
            local listen; listen=$(echo "$ss_output" | grep -c "LISTEN") || listen=0
            local closing; closing=$(echo "$ss_output" | grep -c "CLOSING") || closing=0
            local total=$((estab + syn_sent + syn_recv + fin_wait1 + fin_wait2 + time_wait + close + close_wait + last_ack + listen + closing))
            
            echo "$(date +%s.%N),$estab,$syn_sent,$syn_recv,$fin_wait1,$fin_wait2,$time_wait,$close,$close_wait,$last_ack,$listen,$closing,$total"
            sleep "$INTERVAL"
        done
    ) > "$output_file" 2>&1 &
    echo $!
}

# Function to collect TCP queue depths (Recv-Q, Send-Q)
collect_tcp_queues() {
    echo "[Network Collector] Starting TCP queue collection..." >&2
    local output_file="$OUTPUT_DIR/tcp_queues_${TIMESTAMP}.log"
    local end_time=$((SECONDS + DURATION))
    
    (
        echo "timestamp,total_recv_q,total_send_q,max_recv_q,max_send_q,avg_recv_q,avg_send_q"
        while [ $SECONDS -lt $end_time ]; do
            local ss_output=$(ss -tn 2>/dev/null | tail -n +2)
            if [ -n "$ss_output" ]; then
                local stats=$(echo "$ss_output" | awk '
                    BEGIN { total_recv=0; total_send=0; max_recv=0; max_send=0; count=0 }
                    {
                        recv=$2; send=$3
                        total_recv += recv; total_send += send
                        if (recv > max_recv) max_recv = recv
                        if (send > max_send) max_send = send
                        count++
                    }
                    END {
                        avg_recv = (count > 0) ? total_recv/count : 0
                        avg_send = (count > 0) ? total_send/count : 0
                        print total_recv","total_send","max_recv","max_send","avg_recv","avg_send
                    }
                ')
                echo "$(date +%s.%N),$stats"
            else
                echo "$(date +%s.%N),0,0,0,0,0,0"
            fi
            sleep "$INTERVAL"
        done
    ) > "$output_file" 2>&1 &
    echo $!
}

# Function to collect TCP statistics from /proc/net/snmp
collect_tcp_stats() {
    echo "[Network Collector] Starting TCP stats collection from /proc/net/snmp..." >&2
    local output_file="$OUTPUT_DIR/tcp_stats_${TIMESTAMP}.log"
    local end_time=$((SECONDS + DURATION))
    
    (
        echo "timestamp,active_opens,passive_opens,attempt_fails,estab_resets,curr_estab,in_segs,out_segs,retrans_segs,in_errs,out_rsts"
        local prev_active=0 prev_passive=0 prev_fails=0 prev_resets=0 prev_in_segs=0 prev_out_segs=0 prev_retrans=0 prev_errs=0 prev_rsts=0
        local first=1
        
        while [ $SECONDS -lt $end_time ]; do
            local tcp_line=$(grep "^Tcp:" /proc/net/snmp | tail -1)
            local active=$(echo "$tcp_line" | awk '{print $6}')
            local passive=$(echo "$tcp_line" | awk '{print $7}')
            local fails=$(echo "$tcp_line" | awk '{print $8}')
            local resets=$(echo "$tcp_line" | awk '{print $9}')
            local curr_estab=$(echo "$tcp_line" | awk '{print $10}')
            local in_segs=$(echo "$tcp_line" | awk '{print $11}')
            local out_segs=$(echo "$tcp_line" | awk '{print $12}')
            local retrans=$(echo "$tcp_line" | awk '{print $13}')
            local in_errs=$(echo "$tcp_line" | awk '{print $14}')
            local out_rsts=$(echo "$tcp_line" | awk '{print $15}')
            
            if [ $first -eq 1 ]; then
                echo "$(date +%s.%N),0,0,0,0,$curr_estab,0,0,0,0,0"
                first=0
            else
                echo "$(date +%s.%N),$((active-prev_active)),$((passive-prev_passive)),$((fails-prev_fails)),$((resets-prev_resets)),$curr_estab,$((in_segs-prev_in_segs)),$((out_segs-prev_out_segs)),$((retrans-prev_retrans)),$((in_errs-prev_errs)),$((out_rsts-prev_rsts))"
            fi
            
            prev_active=$active; prev_passive=$passive; prev_fails=$fails; prev_resets=$resets
            prev_in_segs=$in_segs; prev_out_segs=$out_segs; prev_retrans=$retrans
            prev_errs=$in_errs; prev_rsts=$out_rsts
            
            sleep "$INTERVAL"
        done
    ) > "$output_file" 2>&1 &
    echo $!
}

# Function to collect netstat -s summary
collect_netstat_stats() {
    echo "[Network Collector] Collecting netstat -s summary..." >&2
    local output_file="$OUTPUT_DIR/netstat_stats_${TIMESTAMP}.log"
    
    (
        echo "=== netstat -s at start $(date) ==="
        netstat -s 2>/dev/null || ss -s 2>/dev/null || echo "netstat/ss stats not available"
        
        # Collect again at end
        sleep "$DURATION"
        
        echo ""
        echo "=== netstat -s at end $(date) ==="
        netstat -s 2>/dev/null || ss -s 2>/dev/null || echo "netstat/ss stats not available"
    ) > "$output_file" 2>&1 &
    echo $!
}

# Function to collect interface statistics
collect_interface_stats() {
    echo "[Network Collector] Starting interface stats collection..." >&2
    local output_file="$OUTPUT_DIR/interface_stats_${TIMESTAMP}.log"
    local end_time=$((SECONDS + DURATION))
    
    (
        echo "timestamp,iface,rx_bytes,rx_packets,rx_errs,rx_drop,tx_bytes,tx_packets,tx_errs,tx_drop"
        while [ $SECONDS -lt $end_time ]; do
            local ts=$(date +%s.%N)
            while read -r line; do
                local iface=$(echo "$line" | cut -d: -f1 | tr -d ' ')
                if [[ "$iface" =~ ^(eth|ens|enp|wl|wlan|lo|docker|br|veth) ]] || [ "$iface" = "$TARGET_IFACE" ]; then
                    local stats=$(echo "$line" | cut -d: -f2 | awk '{print $1,$2,$3,$4,$9,$10,$11,$12}')
                    echo "$ts,$iface,$(echo $stats | tr ' ' ',')"
                fi
            done < /proc/net/dev
            sleep "$INTERVAL"
        done
    ) > "$output_file" 2>&1 &
    echo $!
}

# Function to collect ethtool statistics (requires root)
collect_ethtool_stats() {
    if [ -n "$TARGET_IFACE" ] && command -v ethtool &> /dev/null; then
        echo "[Network Collector] Collecting ethtool stats for $TARGET_IFACE..." >&2
        local output_file="$OUTPUT_DIR/ethtool_${TIMESTAMP}.log"
        
        (
            echo "=== ethtool -S $TARGET_IFACE at $(date) ==="
            ethtool -S "$TARGET_IFACE" 2>/dev/null || echo "ethtool requires root or interface not found"
            echo ""
            echo "=== ethtool -i $TARGET_IFACE ==="
            ethtool -i "$TARGET_IFACE" 2>/dev/null || echo "Failed"
            echo ""
            echo "=== ethtool -k $TARGET_IFACE (offload features) ==="
            ethtool -k "$TARGET_IFACE" 2>/dev/null || echo "Failed"
        ) > "$output_file" 2>&1 &
        echo $!
    else
        echo "[Network Collector] ethtool not available or no interface specified" >&2
    fi
}

# Function to collect socket stats for target process
collect_process_sockets() {
    if [ -n "$TARGET_PID" ]; then
        echo "[Network Collector] Starting socket collection for PID $TARGET_PID..." >&2
        local output_file="$OUTPUT_DIR/process_sockets_${TIMESTAMP}.log"
        local end_time=$((SECONDS + DURATION))
        
        (
            while [ $SECONDS -lt $end_time ]; do
                echo "=== ss -tnp for PID $TARGET_PID at $(date) ==="
                ss -tnp 2>/dev/null | grep "pid=$TARGET_PID" || echo "No sockets found"
                echo ""
                sleep "$((INTERVAL * 5))"  # Less frequent for this one
            done
        ) > "$output_file" 2>&1 &
        echo $!
    fi
}

# Function to collect listen backlog stats
collect_listen_backlog() {
    echo "[Network Collector] Starting listen backlog collection..." >&2
    local output_file="$OUTPUT_DIR/listen_backlog_${TIMESTAMP}.log"
    local end_time=$((SECONDS + DURATION))
    
    (
        echo "timestamp,local_addr,recv_q,send_q"
        while [ $SECONDS -lt $end_time ]; do
            local ts=$(date +%s.%N)
            ss -tln 2>/dev/null | tail -n +2 | while read -r state recv_q send_q local rest; do
                echo "$ts,$local,$recv_q,$send_q"
            done
            sleep "$INTERVAL"
        done
    ) > "$output_file" 2>&1 &
    echo $!
}

# Function to collect TCP extended info (RTT, congestion window)
collect_tcp_extended() {
    echo "[Network Collector] Starting TCP extended info collection..." >&2
    local output_file="$OUTPUT_DIR/tcp_extended_${TIMESTAMP}.log"
    local end_time=$((SECONDS + DURATION))
    
    (
        while [ $SECONDS -lt $end_time ]; do
            echo "=== ss -ti at $(date) ==="
            ss -ti 2>/dev/null | head -100 || echo "Failed to collect"
            echo ""
            sleep "$((INTERVAL * 5))"
        done
    ) > "$output_file" 2>&1 &
    echo $!
}

# Main collection logic
PIDS=()

# Start collectors
PIDS+=($(collect_tcp_connections))
PIDS+=($(collect_tcp_queues))
PIDS+=($(collect_tcp_stats))
PIDS+=($(collect_netstat_stats))
PIDS+=($(collect_interface_stats))
PIDS+=($(collect_listen_backlog))
PIDS+=($(collect_tcp_extended))

# Optional collectors
if [ -n "$TARGET_IFACE" ]; then
    PIDS+=($(collect_ethtool_stats))
fi

if [ -n "$TARGET_PID" ]; then
    PIDS+=($(collect_process_sockets))
fi

echo "[Network Collector] Started ${#PIDS[@]} background collectors" >&2
echo "[Network Collector] PIDs: ${PIDS[*]}" >&2

# Wait for all collectors to finish
for pid in "${PIDS[@]}"; do
    if [ -n "$pid" ]; then
        wait "$pid" 2>/dev/null || true
    fi
done

echo "[Network Collector] Collection complete. Output files:" >&2
ls -la "$OUTPUT_DIR"/*_${TIMESTAMP}.log 2>/dev/null || echo "No output files found"

