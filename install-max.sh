#!/usr/bin/env bash
set -Eeuo pipefail
step='Подготовка'
trap 'printf "\n[ОШИБКА] %s (строка %s)\n" "$step" "$LINENO" >&2' ERR
run() { step="$1"; shift; printf '\n[....] %s\n' "$step"; "$@"; printf '[ OK ] %s\n' "$step"; }
if (( EUID != 0 )); then exec sudo bash "$0" "$@"; fi
command -v apt-get >/dev/null
echo 'MAX Installer 2.0 — Astra Linux 1.7 / 1.8'
run 'Проверка архитектуры' dpkg --print-architecture
if [[ "$(dpkg --print-architecture)" != amd64 ]]; then echo 'Поддерживается только amd64.' >&2; exit 1; fi
if [[ -r /etc/astra_version ]]; then printf 'Версия Astra: '; cat /etc/astra_version; fi
run 'Обновление индексов' apt-get update
run 'Установка необходимых утилит' apt-get install -y curl ca-certificates gnupg
run 'Создание каталога ключей' install -d -m 0755 /etc/apt/keyrings
repo='deb [signed-by=/etc/apt/keyrings/max.gpg] https://download.max.ru/linux/deb stable main'
step='Проверка репозитория MAX'
if [[ -f /etc/apt/sources.list.d/max.list ]] && ! grep -Fxq "$repo" /etc/apt/sources.list.d/max.list; then
  echo 'Существующий max.list отличается от официального. Проверьте его вручную.' >&2; exit 1
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
if [[ ! -s /etc/apt/keyrings/max.gpg ]]; then
  run 'Загрузка официального ключа' curl -fsSL --retry 3 https://download.max.ru/linux/deb/public.asc -o "$tmp/key.asc"
  run 'Подготовка ключа' gpg --batch --dearmor -o "$tmp/max.gpg" "$tmp/key.asc"
  run 'Установка ключа' install -m 0644 "$tmp/max.gpg" /etc/apt/keyrings/max.gpg
fi
if [[ ! -f /etc/apt/sources.list.d/max.list ]]; then
  printf '%s\n' "$repo" > "$tmp/max.list"
  run 'Подключение репозитория MAX' install -m 0644 "$tmp/max.list" /etc/apt/sources.list.d/max.list
else
  echo '[ OK ] Репозиторий уже подключён'
fi
run 'Обновление индексов MAX' apt-get update
run 'Проверка доступности пакета' apt-cache policy max

step='Проверка обязательных зависимостей MAX'
if ! apt-get -s --no-remove install max; then
  run 'Диагностика зависимостей' apt-cache policy libxcb-ewmh2 pipewire libc6 max
  shopt -s nullglob
  sources=(/etc/apt/sources.list /etc/apt/sources.list.d/*.list)
  active=$(awk '$1=="deb"{print}' "${sources[@]}" 2>/dev/null || true)
  mapfile -t roots < <(printf '%s\n' "$active" | grep -Eo 'https?://(dl|download)\.astralinux\.ru/astra/(frozen/1\.[78]_x86-64/1\.[78]\.[0-9]+(/uu/[0-9]+)?|stable/1\.[78]_x86-64)/(main-repository|repository-main|repository-base)/?' | sed -E 's#/(main-repository|repository-main|repository-base)/?$##;s#https?://download\.#https://dl.#;s#^http://#https://#' | sort -u)
  if (( ${#roots[@]} == 1 )); then
    root="${roots[0]}"
    if [[ "$root" == */1.7_x86-64* ]]; then suite=1.7_x86-64; else suite=1.8_x86-64; fi
    if ! printf '%s\n' "$active" | grep -Eq '/(repository-extended|extended-repository)/?([[:space:]]|$)'; then
      echo "[ВНИМАНИЕ] Расширенный репозиторий: $root/repository-extended/"
      echo 'Подключайте только с разрешения администратора.'
      read -r -p 'Подключить репозиторий? [y/N] ' answer
      if [[ "$answer" != y && "$answer" != Y ]]; then exit 1; fi
      target=/etc/apt/sources.list.d/max-astra-extended.list
      if [[ -e "$target" ]]; then echo 'Файл уже существует; проверьте его вручную.' >&2; exit 1; fi
      printf 'deb %s/repository-extended/ %s main contrib non-free\n' "$root" "$suite" > "$tmp/astra-extended.list"
      run 'Подключение расширенного репозитория Astra' install -m 0644 "$tmp/astra-extended.list" "$target"
      if ! apt-get update; then
        rm -f "$target"
        echo '[ОШИБКА] Индексы не обновились; новый источник удалён.' >&2
        exit 1
      fi
    else
      echo '[INFO] Расширенный источник уже указан; проверяем зависимости.'
    fi
  else
    echo '[ВНИМАНИЕ] Не удалось однозначно определить официальный источник Astra. Настройки не изменены.'
  fi
  run 'Повторная диагностика зависимостей' apt-cache policy libxcb-ewmh2 pipewire libc6 max
fi
run 'Проверка возможности установки MAX' apt-get -s --no-remove install max
run 'Установка MAX' apt-get install --no-remove -y max
step='Проверка установленного пакета'
status=$(dpkg-query -W -f='${Status}' max)
if [[ "$status" != 'install ok installed' ]]; then
  printf '[ОШИБКА] Статус MAX: %s\n' "$status" >&2
  exit 1
fi
run 'Проверка установленного пакета' dpkg-query -W max
printf '\n[ OK ] MAX установлен. Запустите его из меню приложений от обычного пользователя.\n'
