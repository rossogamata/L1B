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

## Додаткові завдання: Sidecar та взаємодія між застосунками

Цей розділ доповнює основну практичну роботу й не замінює попередні завдання. Виконуйте його у власному namespace. Максимальна оцінка за заняття залишається 20 балів; результати додаткових завдань долучіть до звіту, а викладач врахує їх у межах чинних критеріїв.

### Завдання 1. Додати sidecar до наявного Deployment

**Мета:** змінити вже створений Deployment `first-web`, додавши до кожного його Pod-а другий контейнер. Контейнер `status-writer` періодично створюватиме сторінку зі статусом, а nginx-контейнер `web` віддаватиме її через HTTP.

У Kubernetes Pod може містити кілька контейнерів. Вони запускаються на одному вузлі, мають спільну мережу та можуть обмінюватися файлами через спільний том. У цьому завданні використовується `emptyDir`: кожен Pod матиме власний том, який зникне разом із Pod-ом.

#### 1. Оновіть маніфест

Відкрийте свій `deployment.yaml`. У наявному контейнері `web` додайте `volumeMounts`, потім додайте другий контейнер `status-writer` і том `shared-content` у секцію `spec.template.spec`. Збережіть наявні `metadata`, `selector`, `replicas` і labels. У полі `image` контейнера `web` залиште власний image, опублікований у попередньому завданні.

Після змін секція Pod-шаблону має виглядати так:

```yaml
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
          volumeMounts:
            - name: shared-content
              mountPath: /usr/share/nginx/html/status
              readOnly: true
        - name: status-writer
          image: busybox:1.36
          command: ["/bin/sh", "-c"]
          args:
            - |
              while true; do
                now="$(date -u +%FT%TZ)"
                printf '<!doctype html><html><body><h1>Статус від sidecar</h1><p>Оновлено: %s</p></body></html>\n' "$now" > /shared/index.html
                echo "сторінку оновлено: $now"
                sleep 10
              done
          volumeMounts:
            - name: shared-content
              mountPath: /shared
      volumes:
        - name: shared-content
          emptyDir: {}
```

Замініть приклад `image` на власний образ. Відступи в YAML мають значення: `containers` і `volumes` — сусідні поля всередині `spec.template.spec`, а `volumeMounts` належать відповідним контейнерам.

#### 2. Застосуйте зміни та перевірте обидва контейнери

```bash
kubectl apply -n "$NAMESPACE" -f deployment.yaml
kubectl rollout status -n "$NAMESPACE" deployment/first-web
kubectl get pods -n "$NAMESPACE" -l app=first-web
```

Дочекайтеся стану `2/2` для кожного Pod-а. Переконайтеся, що sidecar працює:

```bash
kubectl logs -n "$NAMESPACE" deployment/first-web \
  -c status-writer --tail=5
```

#### 3. Продемонструйте результат через HTTP

У першому вікні термінала запустіть port-forward:

```bash
kubectl port-forward -n "$NAMESPACE" deployment/first-web 8080:80
```

У другому вікні перевірте сторінку, яку створює sidecar і віддає nginx:

```bash
curl http://127.0.0.1:8080/status/
sleep 11
curl http://127.0.0.1:8080/status/
```

Час на сторінці має змінитися. Зупиніть port-forward через `Ctrl+C`.

```mermaid
flowchart LR
    SW[status-writer sidecar] -->|записує index.html| V[emptyDir спільний том Pod-а]
    V -->|змонтовано read-only| W[контейнер web / nginx]
    C[Курсант через port-forward] -->|HTTP GET /status/| W
```

**Поясніть у звіті:** чому два контейнери в одному Pod-і можуть використовувати спільний файл; чому `emptyDir` не є постійним сховищем; чому кожна репліка `first-web` має власний `emptyDir`.

### Завдання 2. Розгорнути другий Deployment і налаштувати взаємодію через Service

**Мета:** створити Deployment `web-checker`, який звертається до вебзастосунку `first-web` за DNS-іменем Service. У цьому сценарії `web-checker` є клієнтом, а `first-web` — сервером.

#### 1. Переконайтеся, що Service `first-web` існує

Якщо ви виконали основну практичну частину про ClusterIP, перевірте наявний Service:

```bash
kubectl get service first-web -n "$NAMESPACE"
kubectl get endpointslices -n "$NAMESPACE" \
  -l kubernetes.io/service-name=first-web
```

Якщо Service ще не створено, збережіть цей маніфест у `service.yaml` і застосуйте його. Selector має відповідати labels Pod-ів Deployment `first-web`:

```yaml
apiVersion: v1
kind: Service
metadata:
  name: first-web
spec:
  type: ClusterIP
  selector:
    app: first-web
  ports:
    - name: http
      port: 80
      targetPort: http
      protocol: TCP
```

```bash
kubectl apply -n "$NAMESPACE" -f service.yaml
kubectl get endpointslices -n "$NAMESPACE" \
  -l kubernetes.io/service-name=first-web
```

Перевірте, що EndpointSlice містить адреси готових Pod-ів. Якщо список порожній, зіставте Service selector із `spec.template.metadata.labels` у Deployment і переконайтеся, що Pod-и готові.

#### 2. Створіть другий Deployment

Створіть файл `web-checker.yaml`. Його Pod надсилатиме HTTP-запит до `http://first-web/` кожні 10 секунд і писатиме результат у журнал:

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web-checker
  labels:
    app: web-checker
spec:
  replicas: 1
  selector:
    matchLabels:
      app: web-checker
  template:
    metadata:
      labels:
        app: web-checker
    spec:
      containers:
        - name: checker
          image: curlimages/curl:8.12.1
          imagePullPolicy: IfNotPresent
          command: ["/bin/sh", "-c"]
          args:
            - |
              while true; do
                echo "Запит до first-web: $(date -u +%FT%TZ)"
                curl --fail --silent --show-error \
                  --output /dev/null \
                  --write-out 'HTTP %{http_code}\n' \
                  http://first-web/
                sleep 10
              done
```

Застосуйте маніфест і дочекайтеся готовності:

```bash
kubectl apply -n "$NAMESPACE" -f web-checker.yaml
kubectl rollout status -n "$NAMESPACE" deployment/web-checker
kubectl get deployments,pods,services -n "$NAMESPACE" -o wide
```

Перевірте журнали клієнтського Deployment:

```bash
kubectl logs -n "$NAMESPACE" deployment/web-checker --since=2m
```

Очікуваний результат — повторювані рядки `HTTP 200`. Це підтверджує, що DNS-ім'я `first-web` знаходиться в межах namespace, а Service спрямовує запити до готових Pod-ів. Якщо Pod має `ImagePullBackOff`, перевірте події та доступність тестового image; за потреби запитайте викладача про дозволений образ.

```mermaid
flowchart LR
    D[Deployment web-checker] --> C[Pod checker]
    C -->|DNS first-web, HTTP :80| S[Service ClusterIP first-web]
    S --> P1[Pod first-web 1]
    S --> P2[Pod first-web 2]
```

#### 3. Перевірте поведінку Service

У власному namespace тимчасово масштабуйте серверний Deployment до нуля, перегляньте EndpointSlice та журнали клієнта, а потім відновіть дві репліки:

```bash
kubectl scale deployment/first-web -n "$NAMESPACE" --replicas=0
kubectl get endpointslices -n "$NAMESPACE" \
  -l kubernetes.io/service-name=first-web
kubectl logs -n "$NAMESPACE" deployment/web-checker --since=1m
kubectl scale deployment/first-web -n "$NAMESPACE" --replicas=2
kubectl rollout status -n "$NAMESPACE" deployment/first-web
kubectl get endpointslices -n "$NAMESPACE" \
  -l kubernetes.io/service-name=first-web
```

Поясніть, чому в Service тимчасово немає готових endpoint-ів, що спостерігає `web-checker`, і як змінюється EndpointSlice після відновлення Deployment. Потім перевірте журнали `web-checker` ще раз і переконайтеся, що запити знову успішні.

**Додайте до звіту:** `web-checker.yaml`, результат перевірки EndpointSlice, фрагмент журналу з успішним HTTP-кодом і коротке пояснення маршруту запиту. Обидва Deployment-и й Service мають бути в одному namespace, тому достатньо короткого DNS-імені `first-web`. З іншого namespace використовували б повне ім'я `first-web.<namespace>.svc.cluster.local`.

Після виконання видаліть створений у цьому додатковому завданні Deployment:

```bash
kubectl delete deployment web-checker -n "$NAMESPACE" --ignore-not-found
```

Service `first-web` і Deployment `first-web` очистіть командами з розділу «Завершення та очищення».
