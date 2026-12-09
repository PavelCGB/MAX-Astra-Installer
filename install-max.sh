#!/usr/bin/env bash
set -Eeuo pipefail
step='Подготовка'
trap 'printf "\n[ОШИБКА] %s (строка %s)\n" "$step" "$LINENO" >&2' ERR
run() { step="$1"; shift; printf '\n[....] %s\n' "$step"; "$@"; printf '[ OK ] %s\n' "$step"; }
if (( EUID != 0 )); then exec sudo bash "$0" "$@"; fi
command -v apt-get >/dev/null
run 'Проверка архитектуры' dpkg --print-architecture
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
if ! apt-get -s install max; then
  run 'Диагностика зависимостей' apt-cache policy libxcb-ewmh2 pipewire
  if grep -Eq '^[[:space:]]*deb[[:space:]].*/frozen/1\.8_x86-64/1\.8\.1/(main-repository|repository-main)/?[[:space:]]' /etc/apt/sources.list /etc/apt/sources.list.d/*.list 2>/dev/null; then
    if ! grep -Eq '^[[:space:]]*deb[[:space:]].*/frozen/1\.8_x86-64/1\.8\.1/(extended-repository|repository-extended)/?[[:space:]]' /etc/apt/sources.list /etc/apt/sources.list.d/*.list 2>/dev/null; then
      echo '[ВНИМАНИЕ] Возможно, нужен расширенный репозиторий Astra 1.8.1.'
      echo 'Подключайте его только с разрешения администратора.'
      read -r -p 'Подключить официальный расширенный репозиторий? [y/N] ' answer
      if [[ "$answer" != y && "$answer" != Y ]]; then exit 1; fi
      target=/etc/apt/sources.list.d/max-astra-extended.list
      if [[ -e "$target" ]]; then echo 'Файл уже существует; проверьте его вручную.' >&2; exit 1; fi
      printf '%s\n' 'deb https://dl.astralinux.ru/astra/frozen/1.8_x86-64/1.8.1/extended-repository/ 1.8_x86-64 main contrib non-free non-free-firmware' > "$tmp/astra-extended.list"
      run 'Подключение расширенного репозитория Astra' install -m 0644 "$tmp/astra-extended.list" "$target"
      run 'Обновление индексов Astra' apt-get update
    fi
  fi
  run 'Повторная диагностика зависимостей' apt-cache policy libxcb-ewmh2 pipewire
fi
run 'Проверка возможности установки MAX' apt-get -s install max

run 'Установка MAX' apt-get install -y max
step='Проверка установленного пакета'
status=$(dpkg-query -W -f='${Status}' max)
if [[ "$status" != 'install ok installed' ]]; then
  printf '[ОШИБКА] Статус MAX: %s\n' "$status" >&2
  exit 1
fi
run 'Проверка установленного пакета' dpkg-query -W max
printf '\n[ OK ] MAX установлен. Запустите его из меню приложений от обычного пользователя.\n'
