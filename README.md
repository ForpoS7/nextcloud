# Контрольная работа № 2 — Nextcloud (vvot20)

Один root-модуль Terraform создаёт сеть, подсеть, группу безопасности, прерываемую ВМ Ubuntu 24.04 LTS с публичным IPv4 и DNS-запись A в существующей зоне `vvot20.itiscl.ru`. Ansible устанавливает Nextcloud **30.0.17** из официального архива с проверкой SHA-256, Apache 2.4, PHP 8.3 и PostgreSQL 16.

Адрес приложения — [http://files.vvot20.itiscl.ru/](http://files.vvot20.itiscl.ru/). Веб-сервер также отвечает по публичному IPv4 ВМ.

Локальная проверка прошла успешно. Terraform получил данные существующей DNS-зоны и образа Ubuntu и сформировал план `5 to add, 0 to change, 0 to destroy`. Проверены синтаксис Playbook, шаблоны, список задач Ansible и передача переменных окружения в WSL. Первое облачное развёртывание выполняется при записи демонстрации.

## Подготовка управляющего компьютера

При первоначальной установке инструментов в Ubuntu WSL выполните из PowerShell:

```powershell
wsl -d Ubuntu -u root --exec apt-get update
wsl -d Ubuntu -u root --exec apt-get install -y python3-venv dnsutils
wsl -d Ubuntu --exec bash -lc 'python3 -m venv "$HOME/.local/share/vvot-nextcloud"'
wsl -d Ubuntu --exec bash -lc '"$HOME/.local/share/vvot-nextcloud/bin/pip" install "ansible-core>=2.19,<2.20"'
```

Из корня репозитория установите коллекции Ansible:

```powershell
$ansibleDir = (wsl -d Ubuntu --exec wslpath -a (Resolve-Path .\ansible).Path).Trim()
wsl -d Ubuntu --cd $ansibleDir --exec bash -lc 'ANSIBLE_CONFIG="$PWD/ansible.cfg" "$HOME/.local/share/vvot-nextcloud/bin/ansible-galaxy" collection install -r requirements.yml'
```

Если CDN Ansible Galaxy недоступен, те же версии коллекций можно установить из официальных GitHub-репозиториев:

```powershell
wsl -d Ubuntu --exec bash -lc '"$HOME/.local/share/vvot-nextcloud/bin/ansible-galaxy" collection install "git+https://github.com/ansible-collections/community.postgresql.git,4.2.4" "git+https://github.com/ansible-collections/community.general.git,10.7.0"'
```

## 1. Развёртывание Terraform

```powershell
yc config profile activate vvot20
$env:YC_TOKEN = (yc iam create-token)

terraform init
terraform validate
terraform plan
terraform apply
$ip = (terraform output -raw vm_public_ip)
$ip
terraform output -raw nextcloud_url
```

## 2. Запуск Ansible

```powershell
$rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
$bytes = New-Object byte[] 24
$rng.GetBytes($bytes)
$env:NEXTCLOUD_DB_PASSWORD = [Convert]::ToBase64String($bytes)
$rng.GetBytes($bytes)
$env:NEXTCLOUD_ADMIN_PASSWORD = [Convert]::ToBase64String($bytes)
$rng.Dispose()
Set-Clipboard -Value $env:NEXTCLOUD_ADMIN_PASSWORD

& .\run-ansible.ps1
```

Скрипт получает `vm_public_ip` через Terraform, записывает один хост в локальный `ansible/inventory.ini` и запускает Ansible Playbook в Linux WSL. Переменные с паролями передаются из текущего окружения. Временная копия приватного ключа в Linux удаляется после выполнения скрипта.

Playbook ждёт доступности SSH, устанавливает пакеты с помощью `apt`, создаёт пользователя и базу `nextcloud` модулями PostgreSQL через пользователя `postgres`, разворачивает архив, применяет конфигурацию Apache и выполняет установку через `occ maintenance:install` от имени `www-data`. Учётная запись администратора называется `admin`. Файл `config/config.php` служит условием пропуска повторной установки.

Виртуальный хост создаётся из Jinja2-шаблона. Apache обслуживает HTTP, имя `files.vvot20.itiscl.ru` и публичный IP. Секреты остаются в текущем окружении, а задачи Ansible, использующие их, помечены `no_log`.

Для проверки повторно запустить:

```powershell
& .\run-ansible.ps1
```

Ожидается `failed=0` и `changed=0` при неизменных параметрах. Nextcloud, данные, база и учётная запись администратора сохраняются.

## 3. Проверка DNS и веб-интерфейса

```powershell
$ip = (terraform output -raw vm_public_ip)
wsl -d Ubuntu --exec dig +short files.vvot20.itiscl.ru
yc dns zone list-records vvot20
curl.exe -sI http://files.vvot20.itiscl.ru/
curl.exe -sI "http://$ip/"
```

`dig` вернет тот же IPv4, что и Terraform.

Для проверки конфигурации на ВМ по SSH:

```powershell
ssh -i "$env:USERPROFILE/.ssh/id_ed25519" "ubuntu@$ip"
```

В Linux-терминале ВМ команды чтения:

```bash
ls -ld /var/www/nextcloud /var/www/nextcloud-data
ls -l /var/www/nextcloud/occ
cat /etc/apache2/sites-available/nextcloud.conf
ls -l /etc/apache2/sites-enabled/
sudo -u postgres psql -l
sudo -u postgres psql -d nextcloud -c '\dt'
sudo -u www-data php /var/www/nextcloud/occ status
sudo -u www-data php /var/www/nextcloud/occ config:system:get trusted_domains
exit
```

## 4. Удаление облачных ресурсов

```powershell
$env:YC_TOKEN = (yc iam create-token)
terraform destroy
terraform state list
yc dns zone list-records vvot20
```

## Официальная документация

- [Nextcloud 30 — установка на Linux](https://docs.nextcloud.com/server/30/admin_manual/installation/source_installation.html)
- [Nextcloud 30 — установка через командную строку](https://docs.nextcloud.com/server/30/admin_manual/installation/command_line_installation.html)
- [Nextcloud 30 — системные требования](https://docs.nextcloud.com/server/30/admin_manual/installation/system_requirements.html)
- [Официальный архив Nextcloud 30.0.17](https://download.nextcloud.com/server/releases/nextcloud-30.0.17.tar.bz2)
- [Yandex Cloud — источник данных DNS-зоны](https://yandex.cloud/ru/docs/terraform/data-sources/dns_zone)
