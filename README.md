# Program-Optimization-2025
Program Optimization course 2025

## Уровень 1 - базовый системный анализ (задание не уд(4))

Цель: понять поведение приложения как процесса Linux и выявить базовые проблемы CPU и общей нагрузки. Нужно поисследовать:

1. Утилизацию CPU:
- распределение нагрузки по ядрам

<img src="pictures/mpstat.png" width="900"/>

<img src="results/run_20251208_002352/plots/level1/cpu_system_per_core.png" alt="Распределение %sys по ядрам" width="900"/>

Среднее потребление CPU ~3–5%, нагрузка равномерна между ядрами, явных горячих ядер нет.

- рост system time

<img src="pictures/proc-stat.png" width="400"/>

<img src="results/run_20251208_002352/plots/level1/cpu_utilization.png" alt="CPU %sys over time" width="900"/>

System time остаётся низким и стабильным, без всплесков — системных узких мест не наблюдается.

- признаки блокировок

<img src="pictures/perf-block.png" width="900"/>

<img src="results/run_20251208_002352/plots/level1/blocked.png" alt="Blocked tasks (vmstat b)" width="900"/>

Блокировки появляются лишь эпизодически в начале прогона; дальше метрика на нуле.

- длину очереди выполнения

<img src="pictures/vmstat.png" width="900"/>

<img src="results/run_20251208_002352/plots/level1/run_queue.png" alt="Run queue (vmstat r)" width="900"/>

Очередь выполнения пуста почти весь прогон, был единичный стартовый всплеск.

2. Активность потоков:
- количество активных потоков

<img src="pictures/proc-task.png" width="400"/>

<img src="results/run_20251208_002352/plots/level1/thread_count.png" alt="Thread count" width="900"/>

Всего 5 потоков.

- признаки ожиданий или частых переключений контекста

<img src="pictures/proc-status.png" width="600"/>

<img src="pictures/perf-cswitch.png" width="900"/> 

<img src="results/run_20251208_002352/plots/level1/context_switches.png" alt="Context switches" width="900"/> 

Переключения контекста равномерные, без резких скачков; ожиданий не видно.

3. Общие системные метрики:
- состояние памяти в рамках общей картины

<img src="pictures/meminfo.png" width="300"/> 

<img src="results/run_20251208_002352/plots/level2/meminfo_cache.png" alt="MemAvailable / cache" width="900"/> 

Доступно ~22 ГБ, кэш/буферы плавно колеблются — давления на память нет.

- общее состояние ввода-вывода

<img src="pictures/iostat.png" width="900"/> 

(см Уровень 2)

<img src="results/run_20251208_002352/plots/level2/disk_throughput.png" alt="Disk throughput" width="900"/> 

Пропускная способность низкая и ровная — диск не загружен.
I/O на уровне десятков КБ/с, задержки не фиксируются — диск не узкое место.

- наличие скачков нагрузки

<img src="pictures/proc-loadavg.png" width="300"/> 

<img src="results/run_20251208_002352/plots/level1/loadavg.png" alt="Load average" width="900"/> 

Load average держится ниже 1, всплесков нет — запас по CPU большой.

---

## Уровень 2 — анализ памяти и диска (задание на хор(7))

Цель: дополнить исследование CPU анализом подсистем памяти и диска. Нужно выполнить все задачи уровня 1 и добавить в отчет:

1. Исследование памяти:
- динамика RSS

<img src="pictures/proc-statm.png" width="300"/> 

<img src="results/run_20251208_002352/plots/level2/memory_rss_vsz.png" alt="RSS / VSZ" width="900"/> 

RSS стабильна, роста не наблюдается — утечек не видно.

- утечки памяти

<img src="pictures/proc-smaps_rollup.png" width="400"/> 

<img src="results/run_20251208_002352/plots/level2/memory_rss_vsz.png" alt="RSS / VSZ" width="900"/> 

smaps показывает стабильные приватные области, утечки маловероятны.

- распределение областей памяти

<img src="pictures/pmap.png" width="400"/> 

- minor и major page faults

<img src="pictures/proc-pid-stat.png" width="200"/> 

<img src="results/run_20251208_002352/plots/level2/pagefaults.png" alt="Page faults" width="900"/> 

Minor fault редки, major отсутствуют — всё в памяти, без мисов.

- поведение page cache (смотрим поля Cached, Buffers, Dirty, Writeback в meminfo и nr_dirty, nr_writeback, pgpgin, pgpgout в proc/vmstat)

<img src="pictures/meminfo-pagecache.png" width="400"/> 

<img src="pictures/proc-vmstat.png" width="400"/> 

<img src="results/run_20251208_002352/plots/level2/vmstat_memory.png" alt="Page cache activity" width="900"/> 

Page cache меняется плавно, pgpgin/pgpgout малы — давление на кэш отсутствует.

2. Исследование дисковой подсистемы:

- интенсивность операций ввода-вывода

<img src="pictures/iostat.png" width="900"/> 

<img src="results/run_20251208_002352/plots/level2/disk_throughput.png" alt="Disk throughput" width="900"/> 

Пропускная способность на уровне десятков КБ/с, средний await ~30 мс — нагрузка низкая, но задержка заметна.

- мелкие синхронные записи

<img src="pictures/pidstat.png" width="700"/> 

<img src="results/run_20251208_002352/plots/level2/proc_io_rates.png" alt="Process I/O throughput" width="900"/> 

I/O процесса маленькое и равномерное, мелких синхронных всплесков нет.

- поведение кэша файловой системы

Короче тоже можно в meminfo посмотреть

<img src="results/run_20251208_002352/plots/level2/cache_stats.png" alt="Filesystem cache" width="900"/> 

Dirty/writeback остаются низкими, сбрасываются быстро — кэш файловой системы стабилен.

- задержки при записи или чтении

<img src="pictures/iostat.png" width="900"/> 

<img src="results/run_20251208_002352/plots/level2/disk_throughput.png" alt="Disk throughput" width="900"/> 

Задержек на чтение/запись не видно, трафик ровный.
Средний await по iostat ~30 мс — задержка заметна, хотя объёмы I/O малы.

- блокировки на файловых операциях

<img src="pictures/iotop.png" width="900"/> 

<img src="results/run_20251208_002352/plots/level1/blocked.png" alt="Blocked tasks" width="900"/> 

Блокировок почти нет, I/O ожидания не копятся.

3. Корреляция с CPU:

- влияет ли дисковая нагрузка на system time

<img src="results/run_20251208_002352/plots/level2/cpu_disk_correlation.png" alt="CPU %sys vs Disk throughput" width="900"/> 

CPU %sys остаётся низким при столь малой дисковой нагрузке — диск не влияет на system time.

- вызывает ли I/O блокировки потоков

<img src="results/run_20251208_002352/plots/level1/blocked.png" alt="Blocked tasks" width="900"/> 

Блокировки не растут при появлении I/O — затор по диску не проявляется.

- прослеживается ли связь между давлением на память и общей производительностью

<img src="results/run_20251208_002352/plots/level2/meminfo_cache.png" alt="MemAvailable / cache" width="900"/> 

Давление на память отсутствует, поэтому влияние на производительность минимально.

## Уровень 3 — анализ сетевого стека и ядра (задание на отл(9))

Цель: расширить анализ уровня 1 и уровня 2 исследованием сетевого поведения, TCP, NIC и механизмов ядра. Нужно добавить в отчет результаты исследования:

1. TCP-подсистемы:

- состояние соединений

<img src="pictures/ss-tan.png" width="900"/> 

<img src="results/run_20251208_002352/plots/level3/tcp_connections.png" alt="TCP connections" width="900"/> 

Число ESTAB/WAIT-состояний стабильно; соединения не накапливаются и не дропаются.
По данным анализа среднее ESTAB ≈46, значимых колебаний не было.

- заполнение очередей Recv-Q и Send-Q

<img src="pictures/ss-tn.png" width="900"/> 

<img src="results/run_20251208_002352/plots/level3/tcp_queues.png" alt="TCP queues" width="900"/> 

Recv-Q пустой, Send-Q лишь кратковременно подрастает — очередей не скапливается.
Были редкие выбросы Send-Q до ~184k (Recv-Q до ~80) — возможны краткие задержки отправки.

- переполнение listen backlog и SYN backlog

<img src="pictures/ss-tln.png" width="900"/> 

<img src="results/run_20251208_002352/plots/level3/listen_backlog.png" alt="Listen backlog" width="900"/> 

Backlog держится на константе, переполнений нет.

- задержки на этапе установления соединений

<img src="pictures/ss-tan.png" width="900"/> 

<img src="results/run_20251208_002352/plots/level3/tcp_connections.png" alt="TCP connections" width="900"/> 

Число активных соединений стабильно, backlog не растёт — задержек при установлении не наблюдается.
- retransmits

<img src="pictures/ss-ti.png" width="900"/> 

<img src="results/run_20251208_002352/plots/level3/tcp_segments.png" alt="TCP segments / retrans" width="900"/> 

Retrans низкие, сегменты идут ровно — потерь или таймаутов не видно.

- RTT

<img src="pictures/ss-ti.png" width="900"/> 

<img src="results/run_20251208_002352/plots/level3/tcp_segments.png" alt="TCP segments / retrans" width="900"/> 

RTT стабилен (по ss -ti), заметных всплесков нет.

2. NIC и низкоуровневый ввод-вывод пакетов:
- статистика приёма и потерь пакетов

<img src="pictures/proc-net-dev.png" width="900"/> 

<img src="results/run_20251208_002352/plots/level3/interface_bytes.png" alt="Interface bytes" width="900"/> 

Трафик умеренный и ровный, существенных скачков не видно.

- поведение RX/TX очередей

<img src="results/run_20251208_002352/plots/level3/interface_bytes.png" alt="Interface bytes" width="900"/> 

Очереди не растут — перегрузки сетевых очередей нет.

- влияние offloading

- рост ошибок на интерфейсе

<img src="pictures/proc-net-dev.png" width="900"/>

<img src="results/run_20251208_002352/plots/level3/interface_errors.png" alt="Interface errors/drops" width="900"/> 

Ошибки/дропы на интерфейсе не увеличиваются, качество линка нормальное.

3. IRQ и softirq:
- распределение прерываний по ядрам

<img src="pictures/proc-interrupts.png" width="900"/>

<img src="results/run_20251208_002352/plots/level3/cpu_time_breakdown.png" alt="CPU time breakdown" width="900"/> 

Время CPU распределено ровно, перекосов по IRQ нет.

- рост NET_RX и NET_TX

<img src="pictures/proc-softirqs.png" width="900"/> 

<img src="results/run_20251208_002352/plots/level3/softirq_net.png" alt="Softirq NET_RX/NET_TX" width="900"/> 

NET_RX/NET_TX остаются низкими — сетевые softirq не перегружают систему.
В логах NET_RX/NET_TX идут нулями, поэтому вывод ограничен: признаков перегрузки нет.

- загрузка ksoftirqd

<img src="results/run_20251208_002352/plots/level3/ksoftirqd_cpu.png" alt="ksoftirqd CPU" width="900"/> 

CPU ksoftirqd близок к нулю, starvation нет.

- признаки softirq starvation

<img src="pictures/proc-softirqs.png" width="900"/> 

<img src="results/run_20251208_002352/plots/level3/softirq_net.png" alt="Softirq NET_RX/NET_TX" width="900"/> 

NET_RX/NET_TX низкие, ksoftirqd CPU ~0 — starvation не проявляется.
Данные по NET_RX/NET_TX в логах нулевые, ksoftirqd максимум 0% — оснований для тревоги нет.

5. Взаимосвязь сетевых и системных проблем:
- влияние page faults на качество сетевых ответов

<img src="pictures/proc-vmstat.png" width="900"/> 

<img src="results/run_20251208_002352/plots/level2/pagefaults.png" alt="Page faults" width="900"/> 

Page faults низкие, влияния на сетевые ответы не ожидается.

- связь сетевых задержек с дисковой нагрузкой

<img src="pictures/ss-ti.png" width="900"/> 

<img src="results/run_20251208_002352/plots/level2/cpu_disk_correlation.png" alt="CPU %sys vs Disk throughput" width="900"/> 

Дисковая нагрузка мала и не коррелирует с сетью — задержки не связаны с I/O.
