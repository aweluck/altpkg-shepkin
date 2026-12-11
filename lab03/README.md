# Лабораторная работа № 3. Многофайловая сборка

Щепкин В.А., КТ-22-04. ALT Workstation 11.1 p11, x86_64.

## Цель

Разделить приложение на модули, исследовать сборку ELF и правила GNU make, собрать две библиотеки и упаковать варианты программы в RPM.

## Структура

- `sources/` содержит main.c, print.c, counter.c, project.h и итоговый Makefile.
- `specs/` содержит spec-файл RPM.
- `env/` содержит параметры сопровождающего и конфигурацию Hasher для стенда.
- `logs/` содержит диагностические протоколы, журналы сборки и таблицы символов.
- `check/` содержит сценарий проверки, три независимых эталона и учебные варианты файлов.

## 1. Раздельная сборка

```sh
cd lab03/sources
gcc -Wall main.c print.c counter.c -o single
./single > ../logs/noargs.stdout
echo $?
./single red green blue > ../logs/three.stdout
wc -l ../logs/three.stdout
gcc -E main.c -o ../logs/main.i
gcc -Wall -c main.c
gcc -Wall -c print.c
gcc -Wall -c counter.c
gcc main.o print.o counter.o -o shepkin
strace -f -e trace=execve -o ../logs/strace.log gcc -Wall main.c print.c counter.c -o traced
```

Справка содержит версию и порядок вызова, идёт в stderr и даёт код 0. Для трёх параметров stdout занимает пять строк. `main.i` содержит прототип из project.h. Модули ELF relocatable включают код, данные, ссылки и записи перемещений для компоновщика. Драйвер вызывает cc1, в котором работает препроцессор, затем as. Для компоновки запускаются collect2, ld и ld.default.

Отдельный заголовок из `check/fixtures/bad-header.h` определяет print_help. После его установки в опытную копию и использования `bad-print.c` компоновщик выдаёт multiple definition, код 1. Защита include исключает повтор внутри одного модуля. Каждый .c имеет отдельную единицу трансляции. Корректная сборка восстановлена.

## 2. Таблицы символов

| Символ | Тип | Определение | Использование | Журнал |
| --- | --- | --- | --- | --- |
| main | T | main.o | старт программы | nm-main.txt |
| print_argument | T | print.o | main.o | nm-print.txt, nm-main.txt |
| print_help | T | print.o | main.o | nm-print.txt, nm-main.txt |
| counter | B | counter.o | main.o, print.o | nm-counter.txt, nm-main.txt, nm-print.txt |
| fprintf | U | libc.so.6 | print.o | nm-print.txt, readelf-ordinary.txt |
| printf | U | libc.so.6 | print.o | nm-print.txt, readelf-ordinary.txt |
| puts | U | libc.so.6 | main.o | nm-main.txt, readelf-ordinary.txt |
| stderr | U | libc.so.6 | print.o | nm-print.txt, readelf-ordinary.txt |

T означает определение в секции кода, B — в .bss, D — в инициализированных данных, U — внешнюю ссылку. В трёх объектах D отсутствует. `comm -23` по отсортированным спискам оставляет fprintf, printf, puts и stderr. После сравнения с именами экспортов libc остаток пуст. Readelf показывает для этих символов GLIBC_2.2.5. В итоговом PIE stderr использует копируемый объект. Ldd разрешает libc, VDSO и загрузчик.

## 3. Правила GNU make

Для воспроизведения ранних этапов применяются `make -f ../check/fixtures/Makefile.explicit`, `Makefile.pattern` и `Makefile.builtin` из sources. Граф строится из целей и реквизитов. После обновления print.c меняются print.o и программа; вывод занимает две строки. Без ребра object → project.h простое изменение заголовка пересборку не вызывает. В исправленном варианте от project.h зависят все три объекта.

`$@` раскрывается в имя цели, `$<` — в первый реквизит, `$^` — в список реквизитов без повторений. Встроенный рецепт %.o: %.c подставляет COMPILE.c и OUTPUT_OPTION. Флаг -o находится перед именем исходника. CFLAGS переопределяется из командной строки. Реальный файл clean блокирует обычную цель без реквизитов. Директива .PHONY оставляет цель очистки доступной при любом наличии файла.

## 4. Статическая библиотека

`ar -t libshepkin.a` показывает print.o и counter.o. `-L. -l:libshepkin.a` выбирает архив по точному имени. Вывод обычной версии и версии на архиве совпал. Встроенное правило GNU make обновляет отдельные элементы архива, ранлиб индексирует символы, .SECONDARY оставляет объектные файлы в каталоге.

Отрицательный опыт проведён в отдельном `~/.tmp/.private/shepkin-lab03-static`. RPM подтвердил отсутствие glibc-devel-static, а gcc -static завершился с «cannot find -lc» и кодом 1. После установки пакета через hsh-install та же компоновка и запуск прошли успешно.

| Вариант | Размер, байт | ls -lh | Строки nm | ldd |
| --- | ---: | --- | ---: | --- |
| Обычный PIE | 18 784 | 19K | 36 | libc.so.6, VDSO, загрузчик |
| Полностью статический ELF | 3 048 088 | 3.0M | 1934 | not a dynamic executable |

Отношение размеров равно 162,27. Обе версии собраны одним GCC в изолированном окружении. Журналы находятся в `logs/static-size.txt`, `logs/static-symbol-counts.txt` и `logs/ldd-full-static.txt`.

## 5. Динамическая библиотека

Сборка непозиционно-независимых объектов в .so дала R_X86_64_32 для .rodata и завершилась с кодом 1. С -fPIC получен ELF shared object с print_argument, print_help и counter. Линковщик ищет библиотеку по -L. Загрузчик использует свои пути. В итоговом ELF есть DT_NEEDED для libshepkin.so, а RUNPATH и RPATH отсутствуют. Без дополнительного пути запуск завершился с кодом 127. ldd показал not found. С локальным LD_LIBRARY_PATH ldd разрешил все зависимости, а cmp подтвердил совпадение вывода с архивным вариантом.

## 6. Тестирование

```sh
cd lab03/sources
make all
make run-shared ARGS='red green blue'
make test
make distclean
```

Собираются shepkin, shepkin-static и shepkin-shared. Три режима для каждого дают девять файлов, оба потока одного запуска записываются вместе. Текст справки использует постоянное имя. При разнице результатов cmp прерывает тест. После изменения BEGIN и пересборки только shepkin цель test-built дала код 2 и указала различие в первой строке. После восстановления и полной сборки получен код 0. Полная очистка оставляет четыре исходных файла и Makefile.

## 7. RPM

Пакет задан как multifile-shepkin 1.0-alt1. Source0 соответствует каталогу multifile-shepkin-1.0 в сжатом архиве. Секции %prep, %build и %check распаковывают, собирают и тестируют проект. %install помещает два исполняемых файла и библиотеку в %buildroot. %files включает эти три пути. На x86_64 RPM раскрыл %_bindir в /usr/bin, %_libdir в /usr/lib64. Используются штатные %optflags.

Сборка выполнена через `hsh-run --workdir="$main" -- rpmbuild -ba /usr/src/RPM/SPECS/multifile-shepkin.spec` при `main=$HOME/.tmp/.private/shepkin-lab03`. Созданы основной RPM, SRPM и multifile-shepkin-debuginfo-1.0-alt1.x86_64.rpm. Отладочный пакет содержит .debug для обоих вариантов и библиотеки, ссылки build-id и исходные тексты.

В /tmp изолированной среды запущены обе установленные программы по имени, без LD_LIBRARY_PATH. Их вывод совпал. Ldd разрешил библиотеку через /lib64/libshepkin.so, соответствующую /usr/lib64/libshepkin.so. Rpm -qf подтвердил владельца. В Provides есть libshepkin.so()(64bit), а в DT_NEEDED динамического исполняемого файла есть libshepkin.so. Пакет закрывает эту зависимость собственным файлом. Внешние RPM Requires содержат libc, загрузчик и служебные зависимости ELF/RPM. У версии на архиве в DT_NEEDED осталась libc.so.6.

Дополнительный вызов sisyphus_check --files сообщил об отсутствии GPG-подписей у локальных RPM. Диагностика сохранена в `logs/sisyphus-check.txt`.

## 8. Автоматическая проверка

```sh
bash -n lab03/check/check-lab03.sh
shellcheck lab03/check/check-lab03.sh
bash lab03/check/check-lab03.sh
```

Сценарий проверяет исходники и учебные варианты в отдельном временном каталоге. При наличии Hasher он создаёт новые рабочие каталоги под ~/.tmp/.private, выполняет отрицательную и положительную статическую компоновку и сам собирает пакет. Если Hasher отсутствует, эти группы отмечаются SKIP. При наличии Hasher ошибки проверок дают FAIL. Для стенда с локальным зеркалом ALT можно задать LAB03_APT_CONFIG. Без переменной Hasher использует настроенные в системе источники.

Штатная локальная проверка завершилась с кодом 0. Итог — 37 PASS, 0 FAIL, 0 SKIP. Полный вывод сохранён в `logs/check-full.log`.

Для повторных прогонов на том же стенде допустим `LAB03_REUSE_HASHER=1`. При этом оба окружения уже созданы для ЛР3, а glibc-devel-static установлен только в shepkin-lab03-static. Сценарий заново копирует текущие исходники, выполняет обе компоновки, пересобирает и устанавливает RPM. По умолчанию он создаёт собственные окружения.

Если нужен локальный источник со стенда, его настройки формируются из `env/p11-apt.conf.in` и `env/p11.list`:

```sh
cfg=$(mktemp)
sed "s|@SOURCES@|$PWD/lab03/env/p11.list|" lab03/env/p11-apt.conf.in > "$cfg"
LAB03_APT_CONFIG="$cfg" bash lab03/check/check-lab03.sh
```

## Вывод

Раздельная компиляция позволяет анализировать символы каждого модуля. GNU make пересобирает затронутые цели по указанным реквизитам. Архив добавляет код проекта в исполняемый файл на этапе компоновки. Вариант с .so требует разрешения библиотеки при запуске. Реальные расхождения и диагностика подтверждены экспериментами.
