#!/bin/bash
# Main Orchestrator - Runs the target application and coordinates all collectors
# Performance Analysis Tool Suite

set -e

# Script directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

# Configuration (can be overridden via environment variables)
APP_PATH="${APP_PATH:-$PROJECT_DIR/app_linux_amd64}"
APP_ARGS="${APP_ARGS:-}"
INTERVAL="${INTERVAL:-1}"
DURATION="${DURATION:-60}"
OUTPUT_DIR="${OUTPUT_DIR:-$PROJECT_DIR/results}"
LEVEL="${LEVEL:-3}"  # 1=CPU only, 2=CPU+Memory+Disk, 3=All including Network+Kernel

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Print usage
usage() {
    cat << EOF
Usage: $0 [OPTIONS]

Performance Analysis Tool - Orchestrates collection of system metrics while running a target application.

OPTIONS:
    -a, --app PATH          Path to the application to analyze (default: $APP_PATH)
    -A, --app-args ARGS     Arguments to pass to the application
    -i, --interval SECONDS  Collection interval in seconds (default: $INTERVAL)
    -d, --duration SECONDS  Total duration to collect metrics (default: $DURATION)
    -o, --output DIR        Output directory for results (default: $OUTPUT_DIR)
    -l, --level LEVEL       Analysis level: 1=Basic CPU, 2=+Memory/Disk, 3=+Network/Kernel (default: $LEVEL)
    -p, --pid PID           Attach to existing process instead of starting new one
    -h, --help              Show this help message

ENVIRONMENT VARIABLES:
    APP_PATH                Same as --app
    APP_ARGS                Same as --app-args  
    INTERVAL                Same as --interval
    DURATION                Same as --duration
    OUTPUT_DIR              Same as --output
    LEVEL                   Same as --level
    TARGET_PID              Same as --pid

EXAMPLES:
    # Run with default settings (analyzes app_linux_amd64 for 60 seconds)
    $0

    # Analyze a specific app for 2 minutes
    $0 --app /path/to/myapp --duration 120

    # Attach to running process
    $0 --pid 12345 --duration 30

    # Quick Level 1 analysis
    $0 --level 1 --duration 30

EOF
    exit 0
}

# Parse command line arguments
ATTACH_PID=""
while [[ $# -gt 0 ]]; do
    case $1 in
        -a|--app)
            APP_PATH="$2"
            shift 2
            ;;
        -A|--app-args)
            APP_ARGS="$2"
            shift 2
            ;;
        -i|--interval)
            INTERVAL="$2"
            shift 2
            ;;
        -d|--duration)
            DURATION="$2"
            shift 2
            ;;
        -o|--output)
            OUTPUT_DIR="$2"
            shift 2
            ;;
        -l|--level)
            LEVEL="$2"
            shift 2
            ;;
        -p|--pid)
            ATTACH_PID="$2"
            shift 2
            ;;
        -h|--help)
            usage
            ;;
        *)
            echo "Unknown option: $1"
            usage
            ;;
    esac
done

# Logging functions
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Check prerequisites
check_prerequisites() {
    log_info "Checking prerequisites..."
    
    local missing=()
    
    # Required tools
    for cmd in mpstat vmstat pidstat iostat; do
        if ! command -v "$cmd" &> /dev/null; then
            missing+=("$cmd (install sysstat package)")
        fi
    done
    
    # Optional but recommended tools
    local optional_missing=()
    for cmd in perf iotop ethtool; do
        if ! command -v "$cmd" &> /dev/null; then
            optional_missing+=("$cmd")
        fi
    done
    
    if [ ${#missing[@]} -gt 0 ]; then
        log_error "Missing required tools:"
        for tool in "${missing[@]}"; do
            echo "  - $tool"
        done
        echo ""
        log_info "Install with: sudo apt-get install sysstat"
        exit 1
    fi
    
    if [ ${#optional_missing[@]} -gt 0 ]; then
        log_warn "Optional tools not available (some metrics will be skipped):"
        for tool in "${optional_missing[@]}"; do
            echo "  - $tool"
        done
    fi
    
    log_success "Prerequisites check passed"
}

# Prepare output directories
prepare_output_dirs() {
    log_info "Preparing output directories..."
    
    # Create timestamped run directory
    RUN_TIMESTAMP=$(date +%Y%m%d_%H%M%S)
    RUN_DIR="$OUTPUT_DIR/run_$RUN_TIMESTAMP"
    
    mkdir -p "$RUN_DIR"/{cpu,memory,disk,network,kernel}
    
    # Save run metadata
    cat > "$RUN_DIR/metadata.json" << EOF
{
    "timestamp": "$RUN_TIMESTAMP",
    "app_path": "$APP_PATH",
    "app_args": "$APP_ARGS",
    "interval": $INTERVAL,
    "duration": $DURATION,
    "level": $LEVEL,
    "hostname": "$(hostname)",
    "kernel": "$(uname -r)",
    "cpus": $(nproc),
    "memory_kb": $(grep MemTotal /proc/meminfo | awk '{print $2}')
}
EOF
    
    log_success "Output directory: $RUN_DIR"
}

# Start the target application
start_application() {
    if [ -n "$ATTACH_PID" ]; then
        if kill -0 "$ATTACH_PID" 2>/dev/null; then
            TARGET_PID="$ATTACH_PID"
            log_info "Attaching to existing process PID: $TARGET_PID"
        else
            log_error "Process $ATTACH_PID does not exist"
            exit 1
        fi
    else
        if [ ! -f "$APP_PATH" ]; then
            log_error "Application not found: $APP_PATH"
            exit 1
        fi
        
        if [ ! -x "$APP_PATH" ]; then
            log_warn "Making application executable..."
            chmod +x "$APP_PATH"
        fi
        
        log_info "Starting application: $APP_PATH $APP_ARGS"
        
        # Start the application in background
        "$APP_PATH" $APP_ARGS &
        TARGET_PID=$!
        
        # Wait a moment for the app to initialize
        sleep 1
        
        if ! kill -0 "$TARGET_PID" 2>/dev/null; then
            log_error "Application failed to start"
            exit 1
        fi
        
        log_success "Application started with PID: $TARGET_PID"
    fi
    
    # Export for collectors
    export TARGET_PID
    echo "$TARGET_PID" > "$RUN_DIR/target_pid"
}

# Start collectors based on level
start_collectors() {
    log_info "Starting collectors (Level $LEVEL)..."
    
    COLLECTOR_PIDS=()
    
    # Export common variables for collectors
    export INTERVAL
    export DURATION
    export TARGET_PID
    
    # Level 1: CPU collectors
    log_info "Starting CPU collector..."
    OUTPUT_DIR="$RUN_DIR/cpu" "$SCRIPT_DIR/collectors/cpu_collector.sh" &
    COLLECTOR_PIDS+=($!)
    
    if [ "$LEVEL" -ge 2 ]; then
        # Level 2: Memory and Disk collectors
        log_info "Starting Memory collector..."
        OUTPUT_DIR="$RUN_DIR/memory" "$SCRIPT_DIR/collectors/memory_collector.sh" &
        COLLECTOR_PIDS+=($!)
        
        log_info "Starting Disk collector..."
        OUTPUT_DIR="$RUN_DIR/disk" "$SCRIPT_DIR/collectors/disk_collector.sh" &
        COLLECTOR_PIDS+=($!)
    fi
    
    if [ "$LEVEL" -ge 3 ]; then
        # Level 3: Network and Kernel collectors
        log_info "Starting Network collector..."
        OUTPUT_DIR="$RUN_DIR/network" "$SCRIPT_DIR/collectors/network_collector.sh" &
        COLLECTOR_PIDS+=($!)
        
        log_info "Starting Kernel collector..."
        OUTPUT_DIR="$RUN_DIR/kernel" "$SCRIPT_DIR/collectors/kernel_collector.sh" &
        COLLECTOR_PIDS+=($!)
    fi
    
    log_success "Started ${#COLLECTOR_PIDS[@]} collectors"
}

# Monitor collection progress
monitor_progress() {
    log_info "Collection in progress (duration: ${DURATION}s)..."
    
    local elapsed=0
    while [ $elapsed -lt $DURATION ]; do
        # Check if target process is still running
        if ! kill -0 "$TARGET_PID" 2>/dev/null; then
            log_warn "Target process $TARGET_PID has terminated"
            break
        fi
        
        # Progress indicator
        local progress=$((elapsed * 100 / DURATION))
        printf "\r  Progress: [%-50s] %d%% (%ds/%ds)" \
            "$(printf '#%.0s' $(seq 1 $((progress / 2))))" \
            "$progress" "$elapsed" "$DURATION"
        
        sleep 5
        elapsed=$((elapsed + 5))
    done
    echo ""
}

# Cleanup function
cleanup() {
    log_info "Cleaning up..."
    
    # Kill collectors
    for pid in "${COLLECTOR_PIDS[@]}"; do
        if kill -0 "$pid" 2>/dev/null; then
            kill "$pid" 2>/dev/null || true
        fi
    done
    
    # Kill target app if we started it
    if [ -z "$ATTACH_PID" ] && [ -n "$TARGET_PID" ]; then
        if kill -0 "$TARGET_PID" 2>/dev/null; then
            log_info "Stopping target application..."
            kill "$TARGET_PID" 2>/dev/null || true
            sleep 1
            kill -9 "$TARGET_PID" 2>/dev/null || true
        fi
    fi
    
    log_success "Cleanup complete"
}

# Set trap for cleanup
trap cleanup EXIT INT TERM

# Wait for collection to complete
wait_for_completion() {
    log_info "Waiting for collectors to finish..."
    
    for pid in "${COLLECTOR_PIDS[@]}"; do
        wait "$pid" 2>/dev/null || true
    done
    
    log_success "All collectors finished"
}

# Generate summary
generate_summary() {
    log_info "Generating summary..."
    
    local summary_file="$RUN_DIR/summary.txt"
    
    cat > "$summary_file" << EOF
================================================================================
Performance Analysis Summary
================================================================================
Run Timestamp: $RUN_TIMESTAMP
Target Application: $APP_PATH
Target PID: $TARGET_PID
Analysis Level: $LEVEL
Duration: ${DURATION}s
Interval: ${INTERVAL}s

Output Directory: $RUN_DIR

Collected Data:
EOF

    # Count files in each directory
    for dir in cpu memory disk network kernel; do
        local count=$(find "$RUN_DIR/$dir" -type f -name "*.log" 2>/dev/null | wc -l)
        echo "  - $dir: $count files" >> "$summary_file"
    done
    
    echo "" >> "$summary_file"
    echo "Next Steps:" >> "$summary_file"
    echo "  1. Run analyze.py to parse and analyze the collected data" >> "$summary_file"
    echo "  2. Run generate_report.py to create a detailed report" >> "$summary_file"
    echo "" >> "$summary_file"
    echo "Commands:" >> "$summary_file"
    echo "  python3 $SCRIPT_DIR/analyze.py $RUN_DIR" >> "$summary_file"
    echo "  python3 $SCRIPT_DIR/generate_report.py $RUN_DIR" >> "$summary_file"
    echo "================================================================================" >> "$summary_file"
    
    cat "$summary_file"
    
    log_success "Summary saved to: $summary_file"
}

# Main execution
main() {
    echo ""
    echo "=============================================="
    echo "  Performance Analysis Tool"
    echo "  Level $LEVEL Analysis"
    echo "=============================================="
    echo ""
    
    check_prerequisites
    prepare_output_dirs
    start_application
    start_collectors
    monitor_progress
    wait_for_completion
    generate_summary
    
    echo ""
    log_success "Analysis complete! Results in: $RUN_DIR"
    echo ""
}

# Run main
main

