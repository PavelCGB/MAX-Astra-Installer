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
run 'Установка MAX' apt-get install -y max
run 'Проверка установленного пакета' bash -c 'test "$(dpkg-query -W -f="${Status}" max)" = "install ok installed" && dpkg-query -W max'
printf '\n[ OK ] MAX установлен. Запустите его из меню приложений от обычного пользователя.\n'
