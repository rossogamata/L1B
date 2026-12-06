# Код до заняття 3: Kubernetes на Proxmox

Цей каталог містить приклад, який:

1. Клонує з Proxmox три Ubuntu 22.04 або 24.04 cloud-init VM за допомогою Terraform; нові VM створюються вимкненими.
2. Налаштовує вузли та встановлює `containerd`, `kubeadm`, `kubelet` і `kubectl` через Ansible.
3. Ініціалізує один control-plane вузол, встановлює Flannel CNI та приєднує два worker-вузли.
4. Перевіряє, що всі вузли перейшли у стан `Ready`.

Це навчальний одно-control-plane кластер, не production-конфігурація і не HA-кластер. Terraform не налаштовує мережу та не створює Ansible inventory: мережу налаштуйте вручну в Proxmox/гостьовій ОС, а фактичні IP внесіть до inventory.

## Передумови

- Proxmox VE із доступним API та cloud-init шаблоном **Ubuntu 22.04 (jammy) або 24.04 (noble), amd64**.
- Cloud-init шаблон має дозволяти SSH ключ і `sudo`. QEMU Guest Agent цим Terraform-кодом вимкнений і для створення VM чи Ansible не потрібен.
- У `template_node_name` вказано Proxmox вузол, де розміщений шаблон; `pve_node_name` задає вузол призначення. Вони можуть збігатися або бути різними. Для клонування між вузлами вкажіть `target_datastore_id`, доступний вузлу призначення, і переконайтеся, що Proxmox cluster/network дозволяє таке клонування.
- До запуску VM налаштуйте мережу вручну в Proxmox або гостьовій ОС. Вузли мають бачити один одного, мати DNS і доступ до пакетних репозиторіїв та образів; можна використати DHCP або статичні адреси.
- Terraform 1.9+ та Ansible Core 2.15+ на робочій машині.
- SSH key pair для доступу до Linux VM.

Поточний приклад зафіксовано на провайдері `bpg/proxmox` версії `0.123.x` та Kubernetes minor `v1.37`. Перед запуском звірте сумісність провайдера з версією вашого Proxmox та чинну політику Kubernetes. У документації провайдера основною ціллю є Proxmox VE 9.x; для Proxmox 8.x є обмеження, а Proxmox 7.x не підтримується цією лінійкою.

## 1. Підготовка Terraform

```bash
cd lesson-03-cluster/terraform
cp terraform.tfvars.example terraform.tfvars
```

Відредагуйте `terraform.tfvars`: задайте endpoint свого Proxmox API, вузол призначення (`pve_node_name`), вузол із шаблоном (`template_node_name`), ID cloud-init шаблону, destination datastore для дисків VM і Cloud-Init drive, шлях до публічного SSH-ключа, VM IDs та ресурси. Для вашого середовища в `proxmox_endpoint` локально вкажіть наданий вами Proxmox URL; `terraform.tfvars` вже ігнорується Git.

API token не записуйте ні у `.tf` файли, ні у `terraform.tfvars`. Передайте його у змінній середовища `PROXMOX_VE_API_TOKEN` або через локальне сховище секретів. Значення має бути **повним рядком** `USER@REALM!TOKENID=SECRET`, наприклад `terraform@pve!l1b=<секрет-токена>`; одного секрету/UUID недостатньо. Не додавайте префікс `PVEAPIToken=`.

Пароль користувача VM задається через `TF_VAR_vm_password`, а не у `terraform.tfvars` чи Git. На macOS zsh можна ввести його без відображення в терміналі:

```zsh
read -s "TF_VAR_vm_password?Пароль для ubuntu: "
echo
export TF_VAR_vm_password
```

Не додавайте пароль до командного рядка або shell history. Позначка `sensitive` приховує його у виводі Terraform, але значення може зберігатися у Terraform state; захищайте state та його резервні копії й не комітьте їх.

Для цієї ізольованої лабораторії у `terraform/versions.tf` тимчасово ввімкнено `insecure = true`, щоб прийняти сертифікат Proxmox, якому робоча машина не довіряє. Це вимикає перевірку TLS-сертифіката: використовуйте лише у довіреній мережі лабораторії, не залишайте для production. Надійний постійний варіант — довірити Proxmox CA або встановити сертифікат із SAN для endpoint.

## 2. Створення VM

Перевірте, що Terraform встановлений, файли відформатовані та план створює тільки ресурси навчальної лабораторії:

```bash
terraform fmt -check
terraform init
terraform validate
terraform plan -out=tfplan
terraform show tfplan
```

Введіть `TF_VAR_vm_password` у тому самому терміналі перед створенням плану. Перегляньте план: він не має показувати значення пароля.

Лише після перегляду плану:

```bash
terraform apply tfplan
terraform output vm_ids
```

`started = false` створює нові VM вимкненими. Через `ignore_changes = [started]` Terraform не керує їхнім подальшим станом живлення: зупиняйте та запускайте їх вручну у веб-інтерфейсі Proxmox. Існуючі VM, які вже є у state, можуть залишитися увімкненими — зупиніть їх у Proxmox перед редагуванням мережевого обладнання.

Перевірте Hardware кожної VM у Proxmox: мережевий пристрій може бути успадкований від шаблону. Відредагуйте, додайте або видаліть NIC, bridge/VLAN та Cloud-Init IP Config вручну; конфігурація не задає IP чи DNS. Після налаштування запустіть VM у Proxmox і перевірте, що ОС отримала адресу та вузли доступні один одному.

Пароль задається через cloud-init під час першого завантаження; зміна Terraform-конфігурації не гарантує скидання пароля на VM, де cloud-init уже завершився. Для нових клонів перевірте пароль, а для існуючої VM скористайтеся доступним способом відновлення облікового запису, не видаляючи VM із даними.

План `tfplan`, state і локальні tfvars містять дані про інфраструктуру; не комітьте їх. `terraform destroy` знищить створені Terraform VM — перед ним обов'язково створіть та перегляньте окремий destroy plan.

## 3. Налаштування вузлів через Ansible

З каталогу `lesson-03-cluster/ansible`:

```bash
cd ../ansible
```

Перед запуском перевірте `inventory/hosts.yml`: це локальний ручний inventory, Terraform його не генерує і не перезаписує. У кожному `ansible_host` вкажіть фактичну адресу VM, до якої з вашої машини доступний SSH; адреси `192.0.2.0/24` у прикладі — TEST-NET і не маршрутизуються. Якщо створювали додаткові VM, внесіть їх у відповідні групи. Також перевірте `ansible_user` та `ansible_ssh_private_key_file`.

У `ansible.cfg` перевірка SSH host key увімкнена. Перед першим запуском Ansible звірте fingerprint кожної VM через Proxmox console, а потім підключіться до VM по SSH і підтвердьте лише перевірений ключ. Не вимикайте host-key checking для обходу цього кроку.

Після перевірки SSH host keys:

```bash
ansible-inventory --graph
ansible all -m ping
ansible-playbook --syntax-check site.yml
ansible-playbook site.yml
```

У `group_vars/all.yml` зафіксовані Kubernetes minor, Pod CIDR, CRI socket і версія Flannel. Якщо змінюєте Pod CIDR або версії, перевірте їхню сумісність і змінюйте значення узгоджено. Під час виконання playbook join token генерується тимчасово, прихований від Ansible output і передається лише worker-вузлам.

## 4. Перевірка

Ansible налаштовує kubeconfig користувача, під яким ви підключилися до control-plane VM. Під'єднайтеся до неї та перевірте:

```bash
kubectl get nodes -o wide
kubectl get pods -A
```

Очікувано всі вузли мають бути `Ready`, а системні Pod-и — працювати. `NotReady` до встановлення CNI є очікуваним; якщо стан не змінився після playbook, перевірте `kubectl describe node`, події, мережеву доступність і журнали компонентів.

### Підключення до кластера з власного ПК

Після успішного запуску Ansible можна скопіювати kubeconfig з control-plane на робочий комп'ютер (у прикладі — macOS). Замініть IP і SSH-ключ, якщо у вашому inventory вони відрізняються:

```bash
mkdir -p ~/.kube
scp -i ~/.ssh/id_ed25519 ubuntu@10.21.1.103:/home/ubuntu/.kube/config ~/.kube/l1b-config
chmod 600 ~/.kube/l1b-config
KUBECONFIG=~/.kube/l1b-config kubectl get nodes -o wide
```

Для цього потрібні SSH-доступ до control-plane та мережевий доступ із Mac до Kubernetes API на TCP 6443. Це адміністративний kubeconfig із широкими правами: зберігайте його приватно, не комітьте в Git і не передавайте курсантам. Для курсантів створюйте окремий доступ із RBAC-обмеженнями.

API Proxmox не надається курсантам. Для наступних практичних видайте їм окремі обмежені kubeconfig/namespace, а не admin kubeconfig із control-plane VM.

## Мережева модель

- Proxmox API використовується лише з машини адміністратора та не має бути відкритим у публічний інтернет.
- Вузли мають зв'язок між собою та з необхідними репозиторіями.
- Kubernetes API слухає TCP 6443; обмежте доступ до нього лабораторною мережею.
- Flannel VXLAN за типової конфігурації використовує UDP 8472 між вузлами. Дозвольте його лише всередині мережі кластера, якщо між VM є firewall.
- Pod CIDR `10.244.0.0/16` не повинен перетинатися з адресами Proxmox/VLAN/маршрутами лабораторії.

## Очищення лабораторії

Видаляйте тільки ці тестові VM після перевірки, що вони належать цьому Terraform state:

```bash
terraform plan -destroy -out=tfplan
terraform show tfplan
terraform apply tfplan
```

Не використовуйте `destroy` у спільному або чужому Terraform state.

## Типові проблеми

| Симптом | Перевірка |
|---|---|
| `x509: certificate is not trusted` під час clone | Для ізольованої лабораторії переконайтеся, що `insecure = true` у provider-конфігурації. Після зміни згенеруйте й перевірте новий план; для постійного використання довірте CA та поверніть `insecure = false`. |
| `403 Permission check failed (/vms/9000, VM.Clone)` | Перевірте, що `PROXMOX_VE_API_TOKEN` починається з точного власника токена, наприклад `root@pam!<TOKENID>=...`. Навіть токен, створений під `root@pam`, може мати обмеження: за `privsep=1` він має окремий ACL, а його ефективні права — перетин прав користувача й токена. Рекомендовано залишити privilege separation увімкненим і призначити токену роль із `VM.Clone` на path `/vms/9000` (вихідний cloud-init template). Після зміни перевірте наявність частково створених VM і згенеруйте новий plan. |
| `unable to find configuration file for VM 9000 on node ...` | Перевірте, на якому вузлі Proxmox розміщений template 9000, задайте його у `template_node_name`, а вузол призначення — у `pve_node_name`. Вкажіть `target_datastore_id`, доступний на destination node. |
| `config file already exists` для VM 9101–9103 | Попередня спроба могла створити VM, але не записати їх у Terraform state. Перевірте `terraform state list` і кожну VM у Proxmox. Якщо VM повністю створена й відповідає конфігурації, імпортуйте її, наприклад: `terraform import 'proxmox_virtual_environment_vm.k8s_node["l1b-cp1"]' pve-cl-02/9101`, потім перегляньте новий plan. Якщо це неповний тимчасовий клон без потрібних даних — видаліть його лише після перевірки; якщо ID належать іншим VM, задайте нові вільні IDs. Не повторюйте apply, доки Terraform state і фактичні VM не узгоджені. |
| Terraform не може клонувати шаблон | PVE API endpoint, сертифікат, права токена, ID шаблону та його доступність на вузлі |
| Terraform довго показує `Creating...` або не отримує адресу | У цій конфігурації Terraform не чекає на IP. Перевірте стан clone task у Proxmox; адресу й NIC налаштуйте вручну після створення VM. |
| Ansible не підключається до VM | Перевірте реальну адресу через Proxmox console (`ip -br -4 addr`), маршрут, доступність TCP 22, SSH public key, користувача та ручний inventory. Переконайтеся, що IP доступна з робочої машини. |
| `kubeadm init` падає на runtime | Стан `containerd`, CRI plugin, socket `/run/containerd/containerd.sock`, `SystemdCgroup` |
| Вузли не `Ready` після `init` | CNI manifest, Pod CIDR, мережа між VM, відсутність перетину CIDR |
| `ImagePullBackOff` у системних Pod-ів | DNS/маршрут і доступ вузлів до registry |
| Worker не приєднується | API TCP 6443 доступний, token не прострочений; повторити playbook, щоб створити короткоживучий token |

## Офіційні джерела

- [bpg/proxmox provider](https://github.com/bpg/terraform-provider-proxmox)
- [Ресурс VM `proxmox_virtual_environment_vm`](https://github.com/bpg/terraform-provider-proxmox/blob/main/docs/resources/virtual_environment_vm.md)
- [Створення VM з cloud-init image](https://github.com/bpg/terraform-provider-proxmox/blob/main/docs/guides/cloud-image.md)
- [Офіційна інструкція встановлення kubeadm](https://kubernetes.io/docs/setup/production-environment/tools/kubeadm/install-kubeadm/)
- [Створення кластера kubeadm](https://kubernetes.io/docs/setup/production-environment/tools/kubeadm/create-cluster-kubeadm/)
- [Container runtimes та cgroup driver](https://kubernetes.io/docs/setup/production-environment/container-runtimes/)
