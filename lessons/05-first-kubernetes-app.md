# Заняття 5. Власний образ, контролери та Service

**Формат:** практичне заняття, 2 пари. **Максимум:** 20 балів.

| Пара | Робота | Орієнтовний розподіл часу |
|---|---|---|
| 1 | Образ, registry, Deployment і типи контролерів | 5 хв підготовка; 25 хв створення/локальна перевірка image; 15 хв публікація; 25 хв Deployment і self-healing; 20 хв розбір контролерів |
| 2 | Самостійне дослідження Service | 15 хв теорія; 30 хв ClusterIP; 30 хв порівняння NodePort/LoadBalancer; 10 хв висновки та звіт; 5 хв очищення |

## Мета заняття

Створити простий вебзастосунок, зібрати власний container image, опублікувати його у доступному registry та розгорнути в особистому namespace. На прикладі Deployment розібрати, чим відрізняються Deployment, ReplicaSet, StatefulSet і DaemonSet. У другій парі самостійно дослідити типи Service: ClusterIP, NodePort і LoadBalancer.

## Результати навчання

Після заняття курсант зможе:

- побудувати image із власним вмістом і перевірити його локально;
- пояснити, чому Kubernetes-вузлам потрібен доступ до registry;
- створити Deployment із власного image і перевірити його Pod-и;
- продемонструвати масштабування та самовідновлення Deployment;
- обґрунтувати, коли використовують ReplicaSet, StatefulSet або DaemonSet;
- пояснити, звідки доступний кожен тип Service та які передумови має LoadBalancer.

## Передумови

- Кластер працює, вузли мають стан `Ready`.
- Курсант під'єднався до кластера персональним kubeconfig з обмеженими правами.
- Власний namespace уже створений або наданий викладачем.
- На власному ПК встановлено Docker Engine і Docker CLI.
- Є обліковий запис у registry, доступному вузлам кластера, або викладач надав інший спосіб публікації image.
- Якщо registry приватний, викладач має заздалегідь налаштувати доступ до image для namespace. Не додавайте паролі й токени до Dockerfile, маніфестів чи Git.

У терміналі, де будете виконувати практичну, задайте власний namespace і перевірте контекст та права:

```bash
export NAMESPACE=shevchenko
kubectl config current-context
kubectl auth can-i create deployments -n "$NAMESPACE"
kubectl auth can-i create services -n "$NAMESPACE"
docker version
```

Замініть `shevchenko` на назву власного namespace. Для двох команд `kubectl auth can-i` очікується `yes`. Персональний kubeconfig не комітьте до Git і не передавайте іншим курсантам.

## Пара 1. Власний image та Deployment

### 1. Створити просту вебсторінку

У терміналі створіть робочу теку:

```bash
mkdir -p l1b-first-app
cd l1b-first-app
```

Створіть файл `index.html` зі своїм текстом:

```html
<!doctype html>
<html lang="uk">
  <head>
    <meta charset="utf-8">
    <title>L1B Kubernetes</title>
  </head>
  <body>
    <h1>Вітаю! Це мій перший застосунок у Kubernetes.</h1>
    <p>Курсант: впишіть своє прізвище.</p>
  </body>
</html>
```

Створіть поруч файл `Dockerfile`:

```dockerfile
FROM nginx:stable-alpine
COPY index.html /usr/share/nginx/html/index.html
```

**Image** — незмінний пакет із файловою системою та інструкціями запуску. **Container** — запущений екземпляр image. Dockerfile описує, як зібрати image; вебсервер nginx у цьому прикладі віддає ваш HTML.

### 2. Зібрати image і перевірити локально

Оберіть у registry власний namespace/обліковий запис і унікальний тег. Нижче — приклад: замініть `myregistryuser` на свій обліковий запис, а `petrenko` — на власний ідентифікатор.

```bash
export IMAGE=docker.io/myregistryuser/l1b-first-app:petrenko-v1
docker build -t "$IMAGE" .
docker image ls "$IMAGE"
docker run --rm -p 8080:80 "$IMAGE"
```

Поки `docker run` працює, відкрийте друге вікно термінала та перевірте сторінку:

```bash
curl http://127.0.0.1:8080
```

У відповіді має бути ваш HTML. Поверніться до першого вікна й зупиніть контейнер через `Ctrl+C`. Якщо порт `8080` зайнятий, виберіть інший локальний порт і змініть його і в команді `-p`, і в URL для `curl`.

### 3. Опублікувати image у registry

Для Docker Hub або іншого підтримуваного registry виконайте інтерактивний вхід, а потім надішліть image:

```bash
docker login docker.io
docker push "$IMAGE"
```

Вводьте облікові дані лише в інтерактивному запиті Docker або використовуйте механізм входу, рекомендований вашим registry. Не записуйте токен у командний рядок, Dockerfile чи Git. Вузли Kubernetes повинні мати мережевий доступ до registry та дозвіл завантажити image. Якщо image приватний, попросіть викладача підготувати pull-доступ у вашому namespace; не зберігайте registry credentials у відкритому маніфесті.

### 4. Створити Deployment

Deployment описує бажаний стан stateless-застосунку: який image запустити та скільки його реплік підтримувати. Створіть файл `deployment.yaml`; замініть image на той самий `IMAGE`, який ви збирали й опублікували:

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: first-web
  labels:
    app: first-web
spec:
  replicas: 2
  selector:
    matchLabels:
      app: first-web
  template:
    metadata:
      labels:
        app: first-web
    spec:
      containers:
        - name: web
          image: docker.io/myregistryuser/l1b-first-app:petrenko-v1
          imagePullPolicy: IfNotPresent
          ports:
            - name: http
              containerPort: 80
              protocol: TCP
```

Застосуйте його у своєму namespace:

```bash
kubectl apply -n "$NAMESPACE" -f deployment.yaml
kubectl rollout status -n "$NAMESPACE" deployment/first-web
kubectl get deployment,replicaset,pods -n "$NAMESPACE" -o wide
```

Очікується Deployment із двома готовими Pod-ами. Kubernetes-вузли завантажують image безпосередньо з registry: наявність image лише на власному ПК не робить його доступним кластеру.

Перевірте застосунок через port-forward:

```bash
kubectl port-forward -n "$NAMESPACE" deployment/first-web 8080:80
```

Не зупиняючи port-forward, у другому вікні перевірте HTTP-відповідь:

```bash
curl http://127.0.0.1:8080
```

Зупиніть port-forward через `Ctrl+C`. Він тимчасово відкриває локальний порт і не замінює Service.

### 5. Масштабування, самовідновлення й оновлення

Змініть кількість реплік на три та перевірте результат:

```bash
kubectl scale deployment/first-web -n "$NAMESPACE" --replicas=3
kubectl rollout status deployment/first-web -n "$NAMESPACE"
kubectl get deployment,replicaset,pods -n "$NAMESPACE"
```

Знайдіть назву одного Pod-а й видаліть його:

```bash
kubectl get pods -n "$NAMESPACE"
kubectl delete pod <назва-pod> -n "$NAMESPACE"
kubectl get pods -n "$NAMESPACE" --watch
```

`<назва-pod>` замініть на фактичне ім'я з попередньої команди. Deployment керує ReplicaSet, а той підтримує задану кількість Pod-ів, тому видалений Pod має бути замінений. Завершіть спостереження через `Ctrl+C`.

Перевірте опис і події, якщо Pod не стає готовим:

```bash
kubectl describe deployment first-web -n "$NAMESPACE"
kubectl get events -n "$NAMESPACE" --sort-by=.metadata.creationTimestamp
```

`ImagePullBackOff` часто означає неправильну назву/тег image, відсутній pull-доступ або недоступність registry. Не використовуйте повторно той самий тег для іншого вмісту: створюйте нову версію, наприклад `petrenko-v2`, щоб уникнути неоднозначності кешування.

### 6. Чим відрізняються контролери

Deployment, ReplicaSet, StatefulSet і DaemonSet — контролери, що підтримують бажаний стан різних workload-ів.

```mermaid
flowchart TB
    D[Deployment<br/>керовані оновлення stateless app] --> RS[ReplicaSet<br/>потрібна кількість однакових Pod-ів]
    RS --> P1[Pod 1]
    RS --> P2[Pod 2]
    STS[StatefulSet<br/>стабільні імена та томи] --> S1[Pod web-0]
    STS --> S2[Pod web-1]
    DS[DaemonSet<br/>Pod на кожному відповідному вузлі] --> N1[Node 1]
    DS --> N2[Node 2]
```

| Контролер | Основне призначення | Ідентичність Pod-ів | Типовий приклад |
|---|---|---|---|
| **Deployment** | Stateless-застосунок, декларативні оновлення, масштабування та rollback | Репліки взаємозамінні | Web/API-сервіс |
| **ReplicaSet** | Підтримувати задану кількість однакових Pod-ів | Репліки взаємозамінні | Зазвичай створюється Deployment; напряму його створюють рідко |
| **StatefulSet** | Workload, якому потрібні стабільна ідентичність, порядок запуску або окреме постійне сховище | Стабільні ordinal-імена на кшталт `db-0`, `db-1`; часто окремий PVC на Pod | Сумісна з StatefulSet база даних або кластерний сервіс |
| **DaemonSet** | Запускати Pod на кожному відповідному вузлі | Прив'язаний до вузла; кількість залежить від вузлів | Лог-агент або вузловий моніторинг |

Важливі відмінності:

- Deployment уже використовує ReplicaSet. Не редагуйте ReplicaSet вручну замість Deployment: контролер може повернути його до стану, заданого Deployment.
- StatefulSet дає стабільні імена й механізм підключення постійних томів, але сам по собі не налаштовує реплікацію або консистентність бази даних.
- DaemonSet не означає «запустити фіксовану кількість копій»: він підтримує Pod на кожному вузлі, що відповідає правилам планування. Taints, tolerations і node selectors можуть виключати вузли.
- Не запускайте StatefulSet або DaemonSet у спільному навчальному кластері без окремого завдання й дозволу викладача. Персональна роль може не мати прав створювати ці типи ресурсів.

Самоперевірка: поясніть, чому для двох реплік вебсайту ви обрали Deployment, а не StatefulSet чи DaemonSet.

## Пара 2. Самостійна робота: типи Service

### 1. Що робить Service

IP Pod-а може змінитися після його заміни. Service має стабільну адресу й знаходить Pod-и за labels через selector. Порти `port` і `targetPort` описують відповідно порт Service та порт контейнера.

```mermaid
flowchart LR
    Client[Клієнт] --> S[Service<br/>selector: app=first-web]
    S --> P1[Pod: app=first-web]
    S --> P2[Pod: app=first-web]
```

### 2. Порівняти типи Service

| Тип | Доступність | Для чого | Передумови та застереження |
|---|---|---|---|
| **ClusterIP** | Усередині кластера | Зв'язок між застосунками; стандартний тип | Не відкриває сервіс напряму для власного ПК |
| **NodePort** | Через `IP-вузла:NodePort` | Тестовий доступ із мережі, що досягає вузлів | Відкриває порт на вузлах; потрібні доступ до мережі та правила firewall. Не застосовувати без дозволу викладача |
| **LoadBalancer** | Через зовнішню IP/hostname балансувальника | Зовнішня точка входу у хмарі або налаштованій bare-metal мережі | Потрібен cloud controller або реалізація на кшталт MetalLB. У Proxmox-кластері зовнішній балансувальник не з'являється автоматично |

`NodePort` зазвичай виділяється з налаштованого діапазону Kubernetes (типове значення — `30000–32767`). Він не створює firewall-правило й не гарантує, що вузол доступний з вашої мережі. `LoadBalancer` може залишатися без зовнішньої IP, якщо в кластері немає реалізації балансувальника.

### 3. Практична перевірка ClusterIP

У другій парі самостійно:

1. Переконайтеся, що Deployment `first-web` готовий і його Pod-и мають label `app=first-web`.
2. Створіть `service.yaml` для `first-web`: `type: ClusterIP`, `port: 80`, `targetPort: http`, selector `app: first-web`.
3. Застосуйте Service у власному namespace та перевірте його адресу й EndpointSlice:

   ```bash
   kubectl apply -n "$NAMESPACE" -f service.yaml
   kubectl get service first-web -n "$NAMESPACE" -o wide
   kubectl get endpointslices -n "$NAMESPACE" \
     -l kubernetes.io/service-name=first-web
   ```

4. Перевірте доступ до Service з тимчасового curl Pod:

   ```bash
   kubectl run service-check \
     -n "$NAMESPACE" \
     --rm -i \
     --restart=Never \
     --image=curlimages/curl:8.12.1 \
     -- curl --fail --silent --show-error \
     "http://first-web.${NAMESPACE}.svc.cluster.local/"
   ```

   У відповіді має бути ваша HTML-сторінка. Якщо кластер не може завантажити тестовий image, зафіксуйте помилку й запитайте викладача про дозволений образ.

5. Поясніть, чому запит проходить через стабільний Service, навіть якщо Pod-и отримують інші IP-адреси.

### 4. Самостійне дослідження NodePort і LoadBalancer

Для обох типів запишіть:

- схему шляху запиту від клієнта до Pod-а;
- звідки має бути доступним сервіс;
- які ресурси/налаштування поза маніфестом потрібні;
- ризик або обмеження такого способу;
- один приклад застосунку, для якого цей тип може бути доречним.

Підготуйте два YAML-фрагменти на основі Service `first-web`:

```yaml
spec:
  type: NodePort
  selector:
    app: first-web
  ports:
    - name: http
      port: 80
      targetPort: http
```

```yaml
spec:
  type: LoadBalancer
  selector:
    app: first-web
  ports:
    - name: http
      port: 80
      targetPort: http
```

Це фрагменти `spec`, не повні маніфести. **Не застосовуйте NodePort або LoadBalancer** без прямого дозволу викладача: NodePort може відкрити порт на всіх вузлах, а LoadBalancer у вашому кластері може бути не налаштований. У межах цього заняття застосовуйте й перевіряйте ClusterIP.

## Завершення та очищення

Після демонстрації видаліть створені Service та Deployment у власному namespace:

```bash
kubectl delete service first-web -n "$NAMESPACE" --ignore-not-found
kubectl delete deployment first-web -n "$NAMESPACE" --ignore-not-found
```

Не видаляйте namespace, спільні ресурси чи ресурси інших курсантів. Локальний Docker image можна залишити для наступних занять.

## Звіт

Надайте викладачу:

1. `Dockerfile` і `index.html` без секретів.
2. Image-ім'я з тегом; не надсилайте registry token або kubeconfig.
3. `deployment.yaml` і вивід `kubectl get deployment,replicaset,pods -n "$NAMESPACE" -o wide`.
4. Короткий доказ локальної перевірки image і перевірки застосунку в кластері.
5. Пояснення результату масштабування та заміни видаленого Pod-а.
6. Таблицю або короткий опис відмінностей Deployment, ReplicaSet, StatefulSet і DaemonSet.
7. `service.yaml`, результат доступу через ClusterIP і порівняння ClusterIP, NodePort та LoadBalancer.

## Критерії оцінювання

| Критерій | Бали |
|---|---:|
| Власний image зібрано й перевірено локально | 3 |
| Image опубліковано у registry та розгорнуто в Deployment; дві репліки Ready | 5 |
| Масштабування або самовідновлення продемонстровано й пояснено | 3 |
| Відмінності чотирьох контролерів пояснені з доречними прикладами | 4 |
| ClusterIP перевірено; NodePort і LoadBalancer коректно порівняно | 3 |
| Звіт, безпечне поводження з доступами та очищення ресурсів | 2 |
| **Разом** | **20** |
