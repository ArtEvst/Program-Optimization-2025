# Отчёт по исследованию производительности приложения

**Дата анализа:** 2025-12-11 12:42:44  
**Время сбора данных:** 20251208_002352  
**Исследуемое приложение:** `/home/artem/Repositories/Program-Optimization-2025/app_linux_amd64`  
**Уровень анализа:** 3  
**Длительность сбора:** 600 секунд  

---

## Информация о системе

| Параметр | Значение |
|----------|----------|
| Hostname | artem-XENIA-15 |
| Kernel | 6.14.0-36-generic |
| CPU Cores | 16 |
| Total Memory | 30.9 GB |


## Краткое резюме

🟡 Здоровье системы: ЕСТЬ ЗАМЕЧАНИЯ

**Всего обнаружено аномалий:** 3

| Критичность | Количество |
|-------------|------------|
| 🔴 Критические | 0 |
| 🟠 Высокие | 0 |
| 🟡 Средние | 3 |
| 🟢 Низкие | 0 |

### Основные проблемы

1. [MEDIUM] **disk/small_writes**: Many small write operations detected - consider buffering
2. [MEDIUM] **network/send_queue**: High Send-Q - network congestion or slow receiver
3. [MEDIUM] **network/connection_failures**: TCP connection failures detected


## Уровень 1 - базовый системный анализ

### 1. Утилизация CPU
- распределение нагрузки по ядрам  
<img src="plots/level1/cpu_system_per_core.png" alt="Распределение %sys по ядрам" width="900"/>
- рост system time  
<img src="plots/level1/cpu_utilization.png" alt="CPU %sys over time" width="900"/>
- признаки блокировок  
<img src="plots/level1/blocked.png" alt="Blocked tasks (vmstat b)" width="900"/>
- длина очереди выполнения  
<img src="plots/level1/run_queue.png" alt="Run queue (vmstat r)" width="900"/>

### 2. Активность потоков
- количество активных потоков  
<img src="plots/level1/thread_count.png" alt="Thread count" width="900"/>
- признаки ожиданий или частых переключений контекста  
<img src="plots/level1/context_switches.png" alt="Context switches" width="900"/>

### 3. Общие системные метрики
- состояние памяти в рамках общей картины  
<img src="plots/level2/meminfo_cache.png" alt="MemAvailable / cache" width="900"/>
- общее состояние ввода-вывода  
<img src="plots/level2/disk_throughput.png" alt="Disk throughput" width="900"/>
- наличие скачков нагрузки  
<img src="plots/level1/loadavg.png" alt="Load average" width="900"/>


## Уровень 2 — анализ памяти и диска

### 1. Исследование памяти
- динамика RSS  
<img src="plots/level2/memory_rss_vsz.png" alt="RSS / VSZ" width="900"/>
- утечки памяти  
<img src="plots/level2/memory_rss_vsz.png" alt="RSS / VSZ" width="900"/>
- распределение областей памяти  
Используйте pmap вывод (нет отдельного графика)
- minor и major page faults  
<img src="plots/level2/pagefaults.png" alt="Page faults" width="900"/>
- поведение page cache  
<img src="plots/level2/vmstat_memory.png" alt="Page cache activity" width="900"/>

### 2. Исследование дисковой подсистемы
- интенсивность операций ввода-вывода  
<img src="plots/level2/disk_throughput.png" alt="Disk throughput" width="900"/>
- мелкие синхронные записи  
<img src="plots/level2/proc_io_rates.png" alt="Process I/O throughput" width="900"/>
- поведение кэша файловой системы  
<img src="plots/level2/cache_stats.png" alt="Filesystem cache" width="900"/>
- задержки при записи или чтении  
<img src="plots/level2/disk_throughput.png" alt="Disk throughput" width="900"/>
- блокировки на файловых операциях  
<img src="plots/level1/blocked.png" alt="Blocked tasks" width="900"/>

### 3. Корреляция с CPU
- влияет ли дисковая нагрузка на system time  
<img src="plots/level2/cpu_disk_correlation.png" alt="CPU %sys vs Disk throughput" width="900"/>
- вызывает ли I/O блокировки потоков  
<img src="plots/level1/blocked.png" alt="Blocked tasks" width="900"/>
- прослеживается ли связь между давлением на память и общей производительностью  
<img src="plots/level2/meminfo_cache.png" alt="MemAvailable / cache" width="900"/>


## Уровень 3 — анализ сетевого стека и ядра

### 1. TCP-подсистемы
- состояние соединений  
<img src="plots/level3/tcp_connections.png" alt="TCP connections" width="900"/>
- заполнение очередей Recv-Q и Send-Q  
<img src="plots/level3/tcp_queues.png" alt="TCP queues" width="900"/>
- переполнение listen backlog и SYN backlog  
<img src="plots/level3/listen_backlog.png" alt="Listen backlog" width="900"/>
- задержки на этапе установления соединений  
<img src="plots/level3/tcp_connections.png" alt="TCP connections" width="900"/>
- retransmits  
<img src="plots/level3/tcp_segments.png" alt="TCP segments" width="900"/>
- RTT  
Нет отдельного графика (ss -ti текстовый)

### 2. NIC и низкоуровневый ввод-вывода пакетов
- статистика приёма и потерь пакетов  
<img src="plots/level3/interface_bytes.png" alt="Interface bytes" width="900"/>
- поведение RX/TX очередей  
<img src="plots/level3/interface_bytes.png" alt="Interface bytes" width="900"/>
- влияние offloading  
Нет графика (ethtool -k текстовый)
- рост ошибок на интерфейсе  
<img src="plots/level3/interface_errors.png" alt="Interface errors/drops" width="900"/>

### 3. IRQ и softirq
- распределение прерываний по ядрам  
<img src="plots/level3/cpu_time_breakdown.png" alt="CPU time breakdown" width="900"/>
- рост NET_RX и NET_TX  
<img src="plots/level3/softirq_net.png" alt="Softirq NET_RX/NET_TX" width="900"/>
- загрузка ksoftirqd  
<img src="plots/level3/ksoftirqd_cpu.png" alt="ksoftirqd CPU" width="900"/>
- признаки softirq starvation  
<img src="plots/level3/softirq_net.png" alt="Softirq NET_RX/NET_TX" width="900"/>

### 5. Взаимосвязь сетевых и системных проблем
- влияние page faults на качество сетевых ответов  
<img src="plots/level2/pagefaults.png" alt="Page faults" width="900"/>
- связь сетевых задержек с дисковой нагрузкой  
<img src="plots/level2/cpu_disk_correlation.png" alt="CPU %sys vs Disk throughput" width="900"/>


## Сводная таблица аномалий

| # | Критичность | Подсистема | Метрика | Описание | Значение |
|---|-------------|------------|---------|----------|----------|
| 1 | 🟡 MEDIUM | disk | small_writes | Many small write operations detected - consider bu... | 922 bytes/write |
| 2 | 🟡 MEDIUM | network | send_queue | High Send-Q - network congestion or slow receiver... | 183939.0 |
| 3 | 🟡 MEDIUM | network | connection_failures | TCP connection failures detected... | 40 |


## Рекомендации

На основе обнаруженных аномалий рекомендуется:

- Использовать буферизацию записи, увеличить размер блоков
- Увеличить производительность обработки сокетов в приложении

## Гипотезы о причинах деградации производительности

### Гипотеза 5: Приложение не успевает обрабатывать данные
Накопление данных в TCP очередях указывает на то, что приложение не успевает 
обрабатывать входящие данные. Возможные причины:
- Блокирующие операции в цикле обработки событий
- Недостаточная производительность обработчиков
- Неоптимальная архитектура приложения

## Приложение

### Файлы с собранными данными

#### cpu/
- `context_switches_20251208_002353.log` (17973 bytes)
- `loadavg_20251208_002353.log` (25599 bytes)
- `mpstat_20251208_002353.log` (1050017 bytes)
- `perf_stat_20251208_002353.log` (571 bytes)
- `pidstat_20251208_002353.log` (373385 bytes)
- `proc_stat_20251208_002353.log` (195747 bytes)
- `thread_count_20251208_002353.log` (13777 bytes)
- `vmstat_20251208_002353.log` (57989 bytes)

#### memory/
- `meminfo_20251208_002353.log` (60789 bytes)
- `pagefaults_20251208_002353.log` (18536 bytes)
- `pmap_20251208_002353.log` (15453 bytes)
- `rss_timeline_20251208_002353.log` (30986 bytes)
- `smaps_summary_20251208_002353.log` (27969 bytes)
- `vmstat_memory_20251208_002353.log` (23658 bytes)

#### disk/
- `cache_stats_20251208_002353.log` (29780 bytes)
- `diskstats_20251208_002353.log` (58158 bytes)
- `fd_stats_20251208_002353.log` (19132 bytes)
- `iostat_20251208_002353.log` (321233 bytes)
- `lsof_20251208_002353.log` (1848 bytes)
- `pidstat_io_20251208_002353.log` (50029 bytes)
- `proc_io_20251208_002353.log` (32528 bytes)

#### network/
- `ethtool_20251208_002353.log` (2831 bytes)
- `interface_stats_20251208_002353.log` (207053 bytes)
- `listen_backlog_20251208_002353.log` (319069 bytes)
- `netstat_stats_20251208_002353.log` (7190 bytes)
- `process_sockets_20251208_002353.log` (9720 bytes)
- `tcp_connections_20251208_002353.log` (28305 bytes)
- `tcp_extended_20251208_002353.log` (3404364 bytes)
- `tcp_queues_20251208_002353.log` (21380 bytes)
- `tcp_stats_20251208_002353.log` (25521 bytes)

#### kernel/
- `cpu_time_breakdown_20251208_002353.log` (363772 bytes)
- `delay_20251208_002353.log` (46 bytes)
- `dmesg_20251208_002353.log` (46 bytes)
- `interrupts_20251208_002353.log` (10575630 bytes)
- `ksoftirqd_20251208_002353.log` (396546 bytes)
- `proc_sched_20251208_002353.log` (1340118 bytes)
- `schedstat_20251208_002353.log` (2587546 bytes)
- `softirq_summary_20251208_002353.log` (24264 bytes)
- `softirqs_20251208_002353.log` (1282710 bytes)
- `syscall_stats_20251208_002353.log` (207 bytes)

---

*Отчёт сгенерирован автоматически инструментом анализа производительности*
