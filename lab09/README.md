# Лабораторная работа № 9. Интернационализация и локализация

Щепкин В.А., группа КТ-22-04. Дисциплина «Сборка и адаптация программных пакетов для отечественных операционных систем».

## Цель работы

Освоить категории локали, интернационализацию программы C, полный цикл создания и обновления переводов GNU gettext, формы множественного числа, штатную интеграцию gettext с Autotools и пакетирование проекта с переводами в ALT Linux p11. Стенд — РДСУ2, ALT Workstation 11.1, x86_64, пользователь `user`. Проект развивается в отдельном клоне `/home/user/work/shepkin/lab09-work`, ветка `dev`.

## 1. Локаль и её категории

Результат `locale` в графическом терминале: `LANG=ru_RU.UTF-8`, `LC_ALL=C`, все категории `C`. `LC_ALL` имеет высший приоритет, затем используется значение отдельной категории `LC_*`, затем `LANG`. GNU gettext также учитывает список языков `LANGUAGE` для сообщений при активной локали, отличной от C. Для воспроизводимых опытов `LANGUAGE` удаляется и явно задаётся `LC_ALL`.

| Категория | Назначение |
|---|---|
| LC_CTYPE | Классификация символов, регистр, многобайтовая кодировка |
| LC_NUMERIC | Десятичный разделитель и группировка обычных чисел |
| LC_TIME | Форматы даты и времени, названия дней и месяцев |
| LC_COLLATE | Порядок сравнения строк и сортировки |
| LC_MONETARY | Форматы денежных сумм, знак валюты |
| LC_MESSAGES | Язык сообщений, выражения подтверждения и отказа |
| LC_PAPER | Формат бумаги |
| LC_NAME | Формат имён людей |
| LC_ADDRESS | Формат адресов |
| LC_TELEPHONE | Формат телефонных номеров |
| LC_MEASUREMENT | Система единиц измерения |
| LC_IDENTIFICATION | Идентификация и сведения о локали |

`locale -a` подтвердил наличие `C`, `C.utf8`, `ru_RU.utf8`, `de_DE.utf8`, `en_US.utf8`. Русские файлы локали под `/usr/lib/locale/ru_RU.utf8` принадлежат `glibc-locales-2.38.0.223.f053ff-alt1.p11.1`. Все необходимые инструменты установлены, включая gettext и gettext-tools 0.21-alt2. Журналы `01-locale.log`, `01-available-locales.log`, `01-packages.log`, `01-locale-package.log`.

| Эксперимент | C | ru_RU.utf8 |
|---|---|---|
| Сортировка (каждый символ на отдельной строке) | A B a b Е Я е ё | a A b B е Е ё Я |
| Дата 12.12.2026 12:00 | Sat Dec 12 12:00:00 2026 | Сб 12 дек 2026 12:00:00 |
| Дробное число | 12.50 | 12,50 |

В исходной версии `counter.c` четыре текстовых сообщения, включая формат счётчика, являются строковыми литералами C. В цикле проверены значения 1, 2, 4, 5, 11, 12, 14, 21, 22, 25. Сравнение вывода при C, русской и немецкой локалях (`01-c.txt`, `01-ru.txt`, `01-de.txt`) не выявило различий, код diff 0. Локаль не изменяет литералы автоматически. Интернационализация — подготовка исходного текста и инфраструктуры для перевода, выполняемая разработчиком. Локализация — перевод и адаптация к правилам конкретного языка, выполняемая переводчиком или сопровождающим пакета. Фиксированные снимки этапов в `check/stages` используются только для повторяемых проверок развития одного проекта.

## 2. Интернационализация программы

Включены `<locale.h>`, `<libintl.h>`. `setlocale(LC_ALL, "")` активирует настройки окружения, `bindtextdomain` связывает домен с каталогом, `textdomain` выбирает текущий домен, `bind_textdomain_codeset` задаёт UTF-8 для перевода. `_()` — краткая обёртка `gettext()`. На раннем этапе домен `shepkin-i18n` и каталог задавались `-DDOMAIN` и `-DLOCALEDIR` при компиляции. Домен отделяет каталоги сообщений разных проектов: приложение может использовать основной домен и домен подключаемого модуля через `dgettext`; несколько приложений могут пользоваться общим каталогом сообщений библиотеки через её домен.

Шаблон поиска: `<каталог>/<локаль или код языка>/LC_MESSAGES/<домен>.mo`. Домен и каталог определяются `bindtextdomain`/`textdomain`, локаль — `setlocale`. В двух протоколах `strace -e trace=openat -y` получены следующие реальные пути:

| Каталог | Суффиксы проверенных путей (по порядку) | Результат |
|---|---|---|
| `/home/user/work/shepkin/lab09-work/lab09/locale` | `ru_RU.utf8/LC_MESSAGES/shepkin-i18n.mo`, `ru_RU/LC_MESSAGES/shepkin-i18n.mo`, `ru.utf8/LC_MESSAGES/shepkin-i18n.mo`, `ru/LC_MESSAGES/shepkin-i18n.mo` | 4 ENOENT |
| `/home/user/work/shepkin/lab09-work/lab09/locale-alt` | те же четыре суффикса | 4 ENOENT |

Протоколы `02-search.trace`, `02-search-alt.trace`, выборки `02-search-paths.log`, `02-search-alt-paths.log`. При отсутствии MO вывод C, ru_RU.utf8 и de_DE.utf8 одинаков, diff 0. После замены макроса LOCALEDIR все пути сместились в `locale-alt`.

## 3. Создание перевода

`xgettext --keyword=_ --add-comments=TRANSLATORS --from-code=UTF-8` создал POT. Заголовок содержит служебные метаданные проекта, `#:` — ссылки на исходный текст, `#.` — извлечённые комментарии, `msgid` — идентификатор (исходная строка), `msgstr` — перевод. Четыре записи с непустым msgid соответствуют четырём вызовам `_()`. Исходный шаблон и результат msginit сохранены как текстовые протоколы `03-template.txt`, `03-po-initial.txt`. `msginit --locale=ru_RU.utf8` добавил `Language: ru` и `Plural-Forms`, содержащую три формы. Заполнены все четыре русские строки. `msgfmt --check --statistics` выдал `4 translated messages`, код 0. MO помещён в `locale/ru/LC_MESSAGES/shepkin-i18n.mo`. Русский и английский выводы совпали с `check/initial-ru.expected`, `check/initial-c.expected`, diff 0. В `03-translation.trace` открытие русского MO успешно.

## 4. Обновление перевода

Изменены сообщения: `Welcome to the file counter.` → `Welcome to the file counter tool.`, добавлено `Results are listed below.`, удалено `Ready.`. После `msgmerge --update --backup=none`:

| Состояние | Реальная запись | Поведение |
|---|---|---|
| fuzzy | `Welcome to the file counter tool.` и старый русский перевод с `#, fuzzy` | исходная английская строка |
| untranslated | `Results are listed below.` с пустым msgstr | исходная английская строка |
| obsolete | `#~ msgid "Ready."` и `#~ msgstr "Готово."` | запись сохранена для повторного использования, в MO не включается |

Статистика до исправления — `2 translated messages, 1 fuzzy translation, 1 untranslated message`. После заполнения новой строки, исправления приветствия и удаления fuzzy — `4 translated messages`. Протоколы `04-merged.txt`, `04-fuzzy-records.txt`, `04-untranslated-records.txt`, `04-obsolete-records.txt`, `04-fuzzy-ru.txt`, `04-updated-ru.txt`. Оба фактических вывода совпали с соответствующими эталонами.

Ручной Makefile описал цепочку `src/counter.c → po/shepkin-i18n.pot → po/ru.po → locale/ru/LC_MESSAGES/shepkin-i18n.mo`. После `touch src/counter.c` команда make последовательно выполнила cc, xgettext, msgmerge, touch PO и msgfmt (`04-chain.log`). Исходными являются C-код, Makefile и PO с результатом работы переводчика. POT, MO и бинарник порождаются инструментами. Ручной Makefile сохранён как проверочный образец `check/stages/Makefile.manual`; окончательный проект использует штатную систему. `.gitignore` исключает POT, MO и GMO. В свежем локальном клоне после фиксации этапа 4 присутствовали исходные файлы и ни одного POT/MO.

## 5. Формы множественного числа

В цикле применён `ngettext("Count: %d file\n", "Count: %d files\n", n)`. В английском единственное число применяется только при n=1, множественное — во всех остальных случаях. Русский заголовок PO задаёт `nplurals=3; plural=(n%10==1 && n%100!=11 ? 0 : n%10>=2 && n%10<=4 && (n%100<10 || n%100>=20) ? 1 : 2);`. Форма 0 — окончание 1, кроме 11; форма 1 — окончания 2–4, кроме 12–14; форма 2 — остальные значения. В `msgid_plural` указана английская множественная форма, `msgstr[0]`, `[1]`, `[2]` содержат три русские формы. `msgfmt --check` завершился успешно.

| n | Форма RU | Русский вывод | Английский вывод |
|---:|---:|---|---|
| 1 | 0 | Найден 1 файл | Count: 1 file |
| 2 | 1 | Найдено 2 файла | Count: 2 files |
| 4 | 1 | Найдено 4 файла | Count: 4 files |
| 5 | 2 | Найдено 5 файлов | Count: 5 files |
| 11 | 2 | Найдено 11 файлов | Count: 11 files |
| 12 | 2 | Найдено 12 файлов | Count: 12 files |
| 14 | 2 | Найдено 14 файлов | Count: 14 files |
| 21 | 0 | Найден 21 файл | Count: 21 files |
| 22 | 1 | Найдено 22 файла | Count: 22 files |
| 25 | 2 | Найдено 25 файлов | Count: 25 files |

Результаты `05-ru.txt`, `05-c.txt` совпали с `check/plural-ru.expected`, `check/plural-c.expected` (diff 0).

## 6. Gettext и Autotools

Корневой `Makefile.am` объявляет `SUBDIRS = src po`, `src/Makefile.am` — исполняемую программу и исходник. `configure.ac` использует `AM_GNU_GETTEXT([external])`, `AM_GNU_GETTEXT_REQUIRE_VERSION([0.21])`, `ALL_LINGUAS="ru"`, `AC_CONFIG_HEADERS`, `AC_CONFIG_FILES([Makefile src/Makefile po/Makefile.in])`. `po/POTFILES.in` перечисляет `src/counter.c`, `po/LINGUAS` содержит ru. `po/Makevars` взят из `/usr/share/gettext/po/Makevars.template`; настроены `DOMAIN = $(PACKAGE)`, ключи xgettext, автор и адрес сообщений об ошибках. `autoreconf -fisv` вызвал autopoint и стандартные инструменты; `autopoint` установил штатные gettext-макросы, `po/Makefile.in.in` и вспомогательные файлы. В окончательном исходнике домен берётся из `PACKAGE` в `config.h`, каталог — из `$(localedir)` через AM_CPPFLAGS. Нет ручного задания домена и системного каталога.

Смена `--enable-summary` / `--disable-summary` посредством AC_ARG_ENABLE, AS_IF, AC_DEFINE определяет или оставляет неопределённым ENABLE_SUMMARY. При включении выводится `Counting completed.` / `Подсчёт завершён.`. В отдельной сборке `make V=1` автоматически вызвал `msgmerge --for-msgfmt` и `msgfmt`, создал `po/ru.gmo`, статистика — 5 переведённых сообщений. `make install` установил перевод под выбранным prefix в `share/locale/ru/LC_MESSAGES`. `diff` двух config.h зафиксировал различие макроса. Русский вывод обоих установленных вариантов совпал с эталонами. `ALL_LINGUAS`, LINGUAS и `ru.po` соответствуют друг другу. Журналы `06-autoreconf.log`, `06-make-on.log`, `06-install-on.log`, `06-on.config.h`, `06-off.config.h`, `06-on-ru.txt`, `06-off-ru.txt`.

## 7. Пакетирование RPM

GEAR-репозиторий `shepkin-i18n` содержит исходники, PO, служебные файлы gettext, профиль, два Makefile.am, spec и `.gear/rules`. `gear-commit` зафиксировал версию 0.1-alt1. BuildRequires: gcc, make, autoconf, automake, gettext, gettext-tools. В `%build` макросы `%autoreconf`, `%configure`, штатная цель `make -C po update-po` и `%make_build` выполняют порождение, настройку, обновление PO и компиляцию. `%makeinstall_std` устанавливает в `%buildroot`; `%check` валидирует PO. `%files` содержит `%_bindir/shepkin-i18n` и `%_datadir/locale/*/LC_MESSAGES/shepkin-i18n.mo`, охватывающий все языки. Файл перевода установлен в `/usr/share/locale/ru/LC_MESSAGES/shepkin-i18n.mo`.

`%def_enable summary` задаёт режим по умолчанию, `%{subst_enable summary}` подставляет `--enable-summary` или `--disable-summary`. Альтернативный `%def_disable summary` выбрал бы выключенное значение по умолчанию. `gear-hsh --rpmbuild-args=--enable=summary` и `--rpmbuild-args=--disable=summary` строят два бинарных RPM из одной версии spec. Непосредственно в журналах зафиксированы вызовы msgmerge, msgfmt, установка ru.gmo как MO в buildroot, создание RPM. Первый опыт на внешнем диске завершился отказом проверки разрешённого префикса Hasher; повторная сборка перенесена в разрешённый каталог `/home/user/.tmp/.private`, без изменения прежних окружений.

| Вариант RPM | `gear-hsh` | msgfmt | Установка и проверка |
|---|---:|---|---|
| 0.1-alt1, `--enable=summary` | 0 | 5 переведённых, проверка успешна | итоговая строка присутствует |
| 0.1-alt1, `--disable=summary` | 0 | 5 переведённых, проверка успешна | итоговой строки нет |

Оба RPM, исходные и debuginfo-пакеты сохранены отдельно в `lab09-rpm-output/on` и `lab09-rpm-output/off`. Контрольная сумма spec совпала до и после обеих сборок (`07-spec-before.sha256`, `07-spec-verification.log`); бинарные RPM имеют разные SHA-256 (`07-rpm.sha256`). Установлены в два отдельных окружения Hasher `shepkin-lab09-on`, `shepkin-lab09-off` с `glibc-locales`. В каждом проверены три языка сообщений: ru_RU.utf8 переводится, C и de_DE.utf8 дают английские исходные строки. Все шесть фактических выводов (`07-on-ru.txt`, `07-on-c.txt`, `07-on-de.txt`, `07-off-ru.txt`, `07-off-c.txt`, `07-off-de.txt`) совпали с эталонами. `rpm -ql shepkin-i18n` перечисляет исполняемый файл и MO, `rpm -qf /usr/share/locale/ru/LC_MESSAGES/shepkin-i18n.mo` в обоих окружениях вернул имя `shepkin-i18n-0.1-alt1.x86_64`. Отдельный GEAR-репозиторий: https://github.com/aweluck/shepkin-i18n (ветка dev, коммит `9b5fc2d0f6061010e50d2557d345a8b82e20ace4`).

## 8. Автоматизированная проверка

`check/check-lab09.sh` выполняет проверки по порядку и создаёт независимые временные каталоги для сборки. Переводы проверяются с явно заданными LC_ALL и удалённой LANGUAGE. При FAIL возвращается ненулевой код, для недоступных изолированных окружений применяется SKIP. `LAB09_RPM_ON_ENV`, `LAB09_RPM_OFF_ENV` указывают на окружения Hasher с установленными вариантами, `LAB09_GEAR_DIR` — на независимый GEAR-клон для сравнения исходников. Сценарий проверяет реальное поведение ранних и окончательных версий, трассировку, формы, штатную сборку и журналы RPM.

`bash -n` завершился с кодом 0. Полный прогон на стенде дал **PASS=27 FAIL=0 SKIP=0**, код 0 (`08-full-check.log`, `.rc`). Повторный запуск при `LANG=de_DE.utf8 LC_ALL=ru_RU.utf8 LANGUAGE=de:ru` дал ту же сводку (`08-alt-locale.log`, `.rc`); сравнение протоколов diff — код 0. В сценарии отдельно проверены LC_MESSAGES при незаданной LC_ALL, приоритет LC_ALL=C и действие LANGUAGE при немецкой локали. Запуск без путей двух окружений Hasher дал PASS=23 FAIL=0 SKIP=4, код 0 (`08-skip.log`, `.rc`).

## Вывод

Освоены средства локализации GNU gettext, категории локали, домены переводов, обновление PO и выбор форм множественного числа. Перевод интегрирован в штатную сборку Autotools и устанавливается пакетным менеджером в системный каталог локалей.
