# Індивідуальний kubeconfig для курсанта

Ця інструкція описує, як адміністратору навчального Kubernetes-кластера видати кожному курсанту окремий kubeconfig із доступом лише до його namespace.

> **Важливо:** не роздавайте курсантам `/etc/kubernetes/admin.conf`, kubeconfig користувача `ubuntu` з control-plane або сертифікат `cluster-admin`. Ця процедура розрахована на kubeadm-кластер, де `/etc/kubernetes/pki/ca.crt` і `/etc/kubernetes/pki/ca.key` є CA, яким API server довіряє клієнтські сертифікати. Ніколи не копіюйте та не надсилайте `ca.key`.

## Модель доступу

Для кожного курсанта адміністратор:

1. Обирає унікальний Kubernetes-логін і namespace.
2. Створює namespace заздалегідь. Це кластерна дія; не надавайте всім курсантам широке право створювати будь-які namespace.
3. Налаштовує Role і RoleBinding у цьому namespace.
4. Підписує CSR курсанта сертифікатом клієнта, використовуючи CA кластера. Приватний ключ створюється та залишається на комп'ютері курсанта.
5. Передає підписаний сертифікат і публічний CA-сертифікат курсанту, який створює власний kubeconfig.

Курсант може працювати з Deployment, ReplicaSet, Pod і Service у своєму namespace. Він не може створювати namespace, читати Secrets, виконувати команди всередині Pod-ів (`exec`) або переглядати вузли кластера.

**Обмеження навчальної моделі:** дозвіл створювати Pod-и потрібен для запуску Deployment і тимчасової перевірки Service. У Kubernetes користувач, який може створювати Pod-и, потенційно може змусити Pod прочитати Secret у тому самому namespace. Не зберігайте там паролі, токени чи інші секрети. Використовуйте окремий навчальний кластер, а для спільного/важливого середовища додатково налаштуйте відповідні політики безпеки.

Role також не обмежує поля, які можна вказати в Service: він сам по собі не забороняє `NodePort` чи `LoadBalancer`. Якщо такі типи не дозволені в лабораторії, адміністратор має забезпечити це політикою admission або відповідною конфігурацією кластера, а не покладатися лише на RBAC чи усне прохання.

## 1. Вибрати унікальні логін і namespace

Приклад для курсанта з прізвищем Шевченко:

```text
Логін (CN сертифіката): shevchenko
Namespace:               shevchenko
```

Використовуйте малі латинські літери, цифри та дефіс. Значення має бути унікальним у кластері й придатним як DNS-label. Якщо прізвища збігаються, погодьте унікальний суфікс, наприклад `shevchenko-02`. В усіх наступних кроках замінюйте `shevchenko` на узгоджене значення.

## 2. Створити namespace і обмежені RBAC-права

На control-plane увійдіть як адміністратор, який має право керувати namespace та RBAC. Наприклад, використовуйте адміністративний обліковий запис через консоль control-plane:

```bash
ssh -i ~/.ssh/id_ed25519 ubuntu@10.21.1.103
kubectl config current-context
kubectl auth can-i create namespaces
```

Переконайтеся, що контекст є адміністративним і ця дія дозволена. Адміністративний kubeconfig потрібен лише для підготовки кластера — ніколи не копіюйте його курсантам.

Задайте логін і створіть окремий namespace:

```bash
export STUDENT=shevchenko
kubectl create namespace "$STUDENT"
```

Якщо namespace вже існує, перевірте, що він справді призначений цьому курсанту; не видаляйте й не перевикористовуйте чужий простір.

Створіть у namespace Role з мінімально потрібними для цього курсу дозволами та RoleBinding для імені з CN сертифіката:

```bash
kubectl apply -f - <<EOF
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: l1b-student
  namespace: ${STUDENT}
rules:
  - apiGroups: ["apps"]
    resources: ["deployments"]
    verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
  - apiGroups: ["apps"]
    resources: ["replicasets"]
    verbs: ["get", "list", "watch"]
  - apiGroups: [""]
    resources: ["configmaps"]
    verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
  - apiGroups: [""]
    resources: ["secrets"]
    verbs: ["get", "create", "update", "patch", "delete"]
  - apiGroups: [""]
    resources: ["pods"]
    verbs: ["get", "list", "watch", "create", "delete"]
  - apiGroups: [""]
    resources: ["pods/exec"]
    verbs: ["create"]
  - apiGroups: [""]
    resources: ["pods/log"]
    verbs: ["get"]
  - apiGroups: [""]
    resources: ["pods/portforward"]
    verbs: ["create"]
  - apiGroups: [""]
    resources: ["services"]
    verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
  - apiGroups: [""]
    resources: ["events"]
    verbs: ["get", "list", "watch"]
  - apiGroups: ["discovery.k8s.io"]
    resources: ["endpointslices"]
    verbs: ["get", "list", "watch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: l1b-student
  namespace: ${STUDENT}
subjects:
  - kind: User
    name: ${STUDENT}
    apiGroup: rbac.authorization.k8s.io
roleRef:
  kind: Role
  name: l1b-student
  apiGroup: rbac.authorization.k8s.io
EOF
```

Role дозволяє керувати ConfigMap і Secret лише у власному namespace. Це необхідно для практичної роботи; через `get` курсант може прочитати Secret свого namespace, а право `pods/exec` дозволяє виконувати команди в його Pod-ах, зокрема читати змонтовані в них дані. Тому в навчальних прикладах використовуйте лише фіктивні значення. Role не дозволяє змінювати RBAC або читати ресурси інших namespace-ів. RoleBinding пов'язує саме Kubernetes-ім'я користувача із сертифіката — `CN` — з правами Role. Role та RoleBinding існують тільки в namespace курсанта.

Перевірте ресурси:

```bash
kubectl get role,rolebinding -n "$STUDENT"
kubectl auth can-i create deployments -n "$STUDENT" --as="$STUDENT"
kubectl auth can-i create configmaps -n "$STUDENT" --as="$STUDENT"
kubectl auth can-i create secrets -n "$STUDENT" --as="$STUDENT"
kubectl auth can-i create pods/exec -n "$STUDENT" --as="$STUDENT"
```

Очікується `yes` для всіх чотирьох перевірок. Для `--as` адміністративному обліковому запису потрібне право `impersonate`; якщо його немає, перевірте доступ після створення kubeconfig у кроці 5.

## 3. Курсант створює ключ і CSR на своєму комп'ютері

Приватний ключ має створюватися на комп'ютері самого курсанта. Не генеруйте його на control-plane та не передавайте приватний ключ адміністратору.

На власному ПК у терміналі задайте погоджене ім'я:

```bash
export STUDENT=shevchenko
export CONTROL_PLANE=10.21.1.103
export ADMIN_SSH_USER=ubuntu
export ADMIN_SSH_KEY="$HOME/.ssh/id_ed25519"
export OUT_DIR="$HOME/.kube/l1b-$STUDENT"

mkdir -p "$OUT_DIR"
chmod 700 "$OUT_DIR"
openssl genrsa -out "$OUT_DIR/$STUDENT.key" 3072
openssl req -new \
  -key "$OUT_DIR/$STUDENT.key" \
  -out "$OUT_DIR/$STUDENT.csr" \
  -subj "/CN=$STUDENT"
chmod 600 "$OUT_DIR/$STUDENT.key"
```

Цей приклад передбачає, що курсант може SSH-підключитися до control-plane, щоб передати CSR і отримати підписаний сертифікат. Якщо SSH-доступ курсантам не надається, адміністратор має організувати окремий захищений канал передавання CSR та сертифіката; не відкривайте для цього Proxmox API.

Передайте на control-plane лише CSR — не `.key`:

```bash
scp -i "$ADMIN_SSH_KEY" \
  "$OUT_DIR/$STUDENT.csr" \
  "$ADMIN_SSH_USER@$CONTROL_PLANE:/tmp/$STUDENT.csr"
```

## 4. Адміністратор підписує CSR

На комп'ютері адміністратора задайте те саме значення `STUDENT`, підключіться до control-plane і підпишіть CSR CA-сертифікатом кластера. Сертифікат діє 90 днів; після завершення терміну потрібно видати новий.

```bash
export STUDENT=shevchenko
export CONTROL_PLANE=10.21.1.103
export ADMIN_SSH_USER=ubuntu
export ADMIN_SSH_KEY="$HOME/.ssh/id_ed25519"

ssh -i "$ADMIN_SSH_KEY" "$ADMIN_SSH_USER@$CONTROL_PLANE" \
  "sudo openssl x509 -req \
  -in /tmp/$STUDENT.csr \
  -CA /etc/kubernetes/pki/ca.crt \
  -CAkey /etc/kubernetes/pki/ca.key \
  -CAcreateserial \
  -CAserial /tmp/$STUDENT.srl \
  -out /tmp/$STUDENT.crt \
  -days 90 -sha256"
```

`ca.key` — кореневий секрет кластера. Він використовується лише на control-plane командою підпису; не копіюйте, не виводьте й не надсилайте його. Якщо CA-ключа немає, кластер використовує зовнішній CA або підписання завершилося помилкою, зупиніться та залучіть адміністратора PKI — не вимикайте перевірку TLS.

Поверніть курсантові підписаний сертифікат, а також публічний CA-сертифікат. CA-сертифікат не є секретом; приватний ключ CA — секрет:

```bash
scp -i "$ADMIN_SSH_KEY" \
  "$ADMIN_SSH_USER@$CONTROL_PLANE:/tmp/$STUDENT.crt" \
  "$HOME/l1b-$STUDENT.crt"
scp -i "$ADMIN_SSH_KEY" \
  "$ADMIN_SSH_USER@$CONTROL_PLANE:/etc/kubernetes/pki/ca.crt" \
  "$HOME/l1b-$STUDENT-ca.crt"
```

Якщо другий `scp` отримує `Permission denied`, адміністратор може безпечно передати публічний `ca.crt` через захищений канал. Не змінюйте дозволи `ca.key` і не копіюйте його для обходу помилки.

Передайте обидва отримані файли (`l1b-$STUDENT.crt` і `l1b-$STUDENT-ca.crt`) конкретному курсанту через захищений канал. Не надсилайте жодному одержувачу приватний `$OUT_DIR/$STUDENT.key`; він має залишитися лише на комп'ютері власника.

Після того як сертифікат отримано, адміністратор може прибрати конкретні тимчасові файли CSR, сертифіката та serial-файл:

```bash
ssh -i "$ADMIN_SSH_KEY" "$ADMIN_SSH_USER@$CONTROL_PLANE" \
  "sudo rm -f /tmp/$STUDENT.csr /tmp/$STUDENT.crt /tmp/$STUDENT.srl"
```

## 5. Курсант створює власний kubeconfig

На комп'ютері курсанта збережіть отримані файли як `$OUT_DIR/$STUDENT.crt` і `$OUT_DIR/ca.crt`, а потім виконайте:

```bash
export KUBECONFIG="$OUT_DIR/config"

kubectl config set-cluster l1b \
  --server="https://$CONTROL_PLANE:6443" \
  --certificate-authority="$OUT_DIR/ca.crt" \
  --embed-certs=true

kubectl config set-credentials "$STUDENT" \
  --client-certificate="$OUT_DIR/$STUDENT.crt" \
  --client-key="$OUT_DIR/$STUDENT.key" \
  --embed-certs=true

kubectl config set-context "$STUDENT@l1b" \
  --cluster=l1b \
  --user="$STUDENT" \
  --namespace="$STUDENT"

kubectl config use-context "$STUDENT@l1b"
chmod 600 "$KUBECONFIG"
```

`CONTROL_PLANE` має бути адресою API server, до якої є мережевий доступ із комп'ютера курсанта; TCP-порт — `6443`. Адреса або DNS-ім'я також має бути включена до SAN API server TLS-сертифіката. Якщо кластер доступний з робочої станції лише через VPN, спочатку під'єднайте VPN. Не використовуйте `--insecure-skip-tls-verify`.

Перевірте контекст і права:

```bash
kubectl config current-context
kubectl auth can-i create deployments
kubectl auth can-i create namespaces
kubectl auth can-i get secrets
kubectl get pods
```

Очікувано: контекст `shevchenko@l1b`, `yes` для створення Deployment, `no` для створення namespace та читання Secrets; `kubectl get pods` успішний (спочатку список може бути порожній). Цей kubeconfig вибирає персональний namespace за замовчуванням, але команди можна також запускати з явним `-n "$STUDENT"`.

Kubeconfig містить приватний ключ у вбудованому вигляді. Зберігайте його приватно, не додавайте `$OUT_DIR` у Git і не пересилайте kubeconfig іншій людині. Не використовуйте цей kubeconfig на спільних чи чужих комп'ютерах.

## Повторна видача та відкликання доступу

- **Планова ротація:** створіть новий ключ і CSR на комп'ютері курсанта, підпишіть CSR, оновіть kubeconfig; попередній ключ видаліть із пристрою.
- **Негайно обмежити доступ:** адміністратор видаляє RoleBinding курсанта в його namespace:

  ```bash
  kubectl delete rolebinding l1b-student -n shevchenko
  ```

- **Завершення курсу:** після перевірки робіт адміністратор може видалити RoleBinding, Role та namespace. Видалення namespace видаляє всі ресурси всередині нього; спершу переконайтеся, що потрібні студентські роботи збережені.

Підписаний сертифікат сам по собі не надає прав до ресурсів; доступ у цьому прикладі надає namespaced RoleBinding. Водночас сертифікат залишається чинним до завершення строку дії, тому не підписуйте його на невизначений термін.
