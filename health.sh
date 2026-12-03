#!/usr/bin/env bash
set -euo pipefail

DISK_LIMIT="${DISK_LIMIT:-85}"
MEM_LIMIT="${MEM_LIMIT:-80}"
LOAD_LIMIT=1.0
LOG_FILE="$HOME/logs/health.log"

mkdir -p "$HOME/logs"

log_message() {
    echo "$1" | tee -a "$LOG_FILE"
}

log_check() {
    local message="$1"
    local level="$2"

    printf '%s [%s] %s\n' "$(get_timestamp)" "$level" "$message" | tee -a "$LOG_FILE"
}

get_hostname() {
    hostname
}

get_timestamp(){
    date +"%Y-%m-%d %H:%M"
}

get_disk_usage() {
    df -P / | awk 'NR==2 {gsub("%", "", $5); printf $5}'
}

get_memory_usage() {
    free | awk '/^Mem:/ {printf "%.0f\n", (($2 - $7) / $2) * 100}'
}

get_system_load() {
    awk '{printf $1}' /proc/loadavg
}

get_cpu_cores() {
    nproc
}

check_status() {
    local value="$1"
    local limit="$2"

    if awk -v value="$value" -v limit="$limit" 'BEGIN {exit !(value > limit)}'; then
        echo "WARN"
    else
        echo "OK"
    fi
}

run_health_check() {
    local hostname
    local timestamp
    local disk_usage
    local memory_usage
    local system_load
    local cpu_cores

    local warning=0

    hostname=$(get_hostname)
    timestamp=$(get_timestamp)
    disk_usage=$(get_disk_usage)
    memory_usage=$(get_memory_usage)
    system_load=$(get_system_load)
    cpu_cores=$(get_cpu_cores)

    log_message "System health: $hostname ($timestamp)"

    local disk_status
    disk_status=$(check_status "$disk_usage" "$DISK_LIMIT")
    if [[ "$disk_status" == "WARN" ]]; then
        warning=1
    fi

    log_check "Disk   ${disk_usage}% $disk_status (limit ${DISK_LIMIT}%)" "$disk_status"

    local memory_status
    memory_status=$(check_status "$memory_usage" "$MEM_LIMIT")
    if [[ "$memory_status" == "WARN" ]]; then
        warning=1
    fi

    log_check "Memory   ${memory_usage}%   $memory_status (limit ${MEM_LIMIT}%)" "$memory_status"

    local load_limit
    load_limit=$(awk -v cores="$cpu_cores" -v limit="$LOAD_LIMIT" 'BEGIN {printf "%.2f", cores * limit}')

    local load_status
    load_status=$(check_status "$system_load" "$load_limit")
        if [[ "$load_status" == "WARN" ]]; then
            warning=1
        fi

    log_check "Load     $system_load on $cpu_cores cores   $load_status (limit $load_limit)" "$load_status"

    log_message "----------------------------------------"
    return "$warning"
}
run_health_check