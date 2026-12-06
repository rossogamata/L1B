# Заняття 4. Підключення до кластера та перший застосунок

**Формат:** самостійне опрацювання. **Орієнтовний час:** 2–3 години.

## Мета заняття

Самостійно під'єднатися до навчального Kubernetes-кластера за допомогою персонального kubeconfig, створити власний namespace, розгорнути в ньому вебзастосунок через Deployment, надати йому внутрішній доступ через Service та перевірити застосунок двома способами.

## Результат роботи

Після заняття ви зможете:

- пояснити, для чого потрібні kubeconfig, Namespace, Deployment і Service;
- створити власний простір імен за прізвищем;
- розгорнути Deployment і перевірити його Pod-и;
- створити Service типу `ClusterIP` і пояснити, як він знаходить Pod-и;
- відкрити застосунок через `kubectl port-forward` та звернутися до нього через Service зсередини кластера.

## Передумови та підготовка

Потрібні:

- доступ до навчального кластера та інтернет-з'єднання з комп'ютера;
- встановлені `kubectl` і SSH-клієнт;
- персональний kubeconfig, наданий викладачем;
- персональне прізвище для назви namespace.

Викладач має надати персональний kubeconfig із правами лише на навчальні завдання. Не використовуйте `admin.conf` викладача або kubeconfig з правами `cluster-admin`. Створення namespace є кластерною, а не namespace-локальною дією; у спільному кластері викладач може створити ваш namespace заздалегідь і надати вам права лише всередині нього. Якщо персонального kubeconfig ще немає або команда нижче повідомляє про відсутність прав, зупиніться й зверніться до викладача: не намагайтеся отримати ширші права самостійно.

Kubeconfig містить облікові дані. Не надсилайте його в чатах, не додавайте у Git і не передавайте іншим курсантам.

## 1. Підключення до кластера за допомогою kubeconfig

Збережіть отриманий файл, наприклад `l1b-student.yaml`, у теці `Downloads`. У macOS відкрийте Terminal і виконайте:

```bash
mkdir -p ~/.kube
cp ~/Downloads/l1b-student.yaml ~/.kube/l1b-student.yaml
chmod 600 ~/.kube/l1b-student.yaml
export KUBECONFIG="$HOME/.kube/l1b-student.yaml"
```

Якщо викладач надав файл в іншому місці або під іншою назвою, змініть шлях у командах. `chmod 600` обмежує читання файла вашим обліковим записом. Змінна `KUBECONFIG` діє в поточному вікні термінала; відкриваючи нове вікно, задайте її знову.

Перевірте, який контекст вибрано, і чи маєте право створити namespace:

```bash
kubectl config current-context
kubectl auth can-i create namespaces
```

Остання команда звертається до Kubernetes API і має відповісти `yes`, якщо за умовами заняття вам дозволено створювати namespace. Якщо команда повідомляє про помилку з'єднання, перевірте VPN/мережу й інструкції викладача. Якщо відповідь `no`, namespace має створити викладач і надати вам доступ до нього — не просіть і не використовуйте cluster-admin kubeconfig.

> **Важливо:** не додавайте цей kubeconfig у репозиторій навіть після завершення заняття. Він є персональним секретом доступу до кластера.

## 2. Namespace: власний простір курсанта

**Namespace** (простір імен) групує Kubernetes-ресурси в межах одного кластера. Він допомагає відокремити ресурси різних курсантів за назвами, правами доступу, квотами та політиками. Namespace не є повною межею безпеки сам по собі: права визначаються RBAC, а мережева ізоляція — окремими NetworkPolicy та конфігурацією кластера.

Для цього заняття використайте прізвище латиницею, малими літерами. Назва має відповідати DNS-формату: літери `a-z`, цифри та дефіс; без пробілів і великих літер, довжина — до 63 символів. Якщо однакове прізвище мають кілька курсантів, додайте ініціал або номер, погоджений із викладачем. Наприклад, прізвище `Shevchenko` можна записати як `shevchenko`.

Задайте власну назву namespace у змінній `NAMESPACE`. Якщо викладач дозволив створення namespace вашим обліковим записом, створіть його командою:

```bash
export NAMESPACE=shevchenko
kubectl create namespace "$NAMESPACE"
```

У командах надалі замініть `shevchenko` на власне прізвище. Змінна зберігається лише в поточному терміналі. Якщо namespace заздалегідь створив викладач, використайте погоджену назву та переконайтеся, що маєте до нього доступ. Усі створені в наступних кроках ресурси додавайте саме до цього namespace за допомогою параметра `-n "$NAMESPACE"`.

Перевірте доступ до ресурсів у namespace:

```bash
kubectl auth can-i create deployments -n "$NAMESPACE"
kubectl get pods -n "$NAMESPACE"
```

Для цього курсу очікується `yes` на створення Deployment; початковий список Pod-ів може бути порожній. У межах обмеженого персонального доступу перегляд самого об'єкта Namespace може бути заборонений — це нормально.

Якщо namespace вже існує, не видаляйте й не використовуйте його без дозволу. Переконайтеся, що це ваш простір, або погодьте унікальну назву з викладачем.

## 3. Deployment: запуск застосунку

**Deployment** описує бажаний стан застосунку: який контейнер запустити, скільки копій (реплік) підтримувати та як оновлювати їх. Deployment створює ReplicaSet, а той стежить, щоб потрібна кількість Pod-ів працювала. Якщо Pod буде видалений або завершиться з помилкою, контролер спробує створити заміну.

Створіть файл `deployment.yaml`:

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
        - name: nginx
          image: nginx:stable
          ports:
            - name: http
              containerPort: 80
              protocol: TCP
```

Застосуйте маніфест у своєму namespace та дочекайтеся готовності:

```bash
kubectl apply -n "$NAMESPACE" -f deployment.yaml
kubectl rollout status -n "$NAMESPACE" deployment/first-web
kubectl get deployment,replicaset,pods -n "$NAMESPACE" -o wide
```

Успішно розгорнутий Deployment матиме дві готові репліки. Перевірте його опис:

```bash
kubectl describe deployment first-web -n "$NAMESPACE"
```

Зверніть увагу на `replicas`, образ контейнера, селектор і Pod-и. `spec.selector.matchLabels` має відповідати міткам `spec.template.metadata.labels`; за цими мітками Deployment знаходить Pod-и, якими керує. Якщо стан Pod-а не `Running` або він не `Ready`, перегляньте `kubectl describe pod` та події у вашому namespace. Першого завантаження образу може знадобитися час.

Схема керування:

```mermaid
flowchart TB
    D[Deployment<br/>replicas: 2] --> R[ReplicaSet]
    R --> P1[Pod 1<br/>nginx]
    R --> P2[Pod 2<br/>nginx]
    R -. створює заміну, якщо Pod зникає .-> P3[Pod replacement]
```

## 4. Service: стабільна адреса для Pod-ів

Pod-и можуть отримувати нові IP-адреси, наприклад після перезапуску або заміни. **Service** надає стабільну точку доступу до групи Pod-ів і розподіляє запити між готовими Pod-ами, які відповідають його селектору.

Створіть файл `service.yaml`:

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

Застосуйте Service і перевірте, чи він має адреси Pod-ів за селектором:

```bash
kubectl apply -n "$NAMESPACE" -f service.yaml
kubectl get service first-web -n "$NAMESPACE"
kubectl get endpointslices -n "$NAMESPACE" \
  -l kubernetes.io/service-name=first-web
```

Селектор Service `app: first-web` має збігатися з мітками Pod-шаблону в Deployment. У списку EndpointSlice мають з'явитися адреси готових Pod-ів. У межах кластера Service доступний за DNS-іменем `first-web.<namespace>.svc.cluster.local`; у тому самому namespace достатньо короткого імені `first-web`.

У цьому занятті використовується `ClusterIP`: адреса доступна всередині кластера, але сама по собі не відкриває застосунок назовні. Це типовий безпечний спосіб надати внутрішній доступ.

## 5. Перевірка доступу до застосунку

### 5.1. Локальний доступ через port-forward

`kubectl port-forward` тимчасово перекидає порт із вашого комп'ютера до Pod-а, вибраного Deployment. У першому вікні термінала запустіть:

```bash
kubectl port-forward -n "$NAMESPACE" deployment/first-web 8080:80
```

Не закриваючи це вікно, у другому вікні Terminal задайте kubeconfig і namespace та перевірте сторінку:

```bash
export KUBECONFIG="$HOME/.kube/l1b-student.yaml"
export NAMESPACE=shevchenko
curl -I http://127.0.0.1:8080
```

У відповіді очікується HTTP `200 OK`. Також можна відкрити `http://127.0.0.1:8080` у браузері. Зупиніть `port-forward` клавішами `Ctrl+C`.

Цей спосіб зручний для локальної перевірки, але працює лише поки команда виконується. Він не є постійною публікацією застосунку в мережі.

### 5.2. Доступ через Service усередині кластера

Service типу `ClusterIP` призначений для доступу зсередини кластера. Перевірте DNS-ім'я та HTTP-відповідь, створивши тимчасовий Pod із `curl` у власному namespace:

```bash
kubectl run service-check \
  -n "$NAMESPACE" \
  --rm -i \
  --restart=Never \
  --image=curlimages/curl:8.12.1 \
  -- curl --fail --silent --show-error \
  "http://first-web.${NAMESPACE}.svc.cluster.local/"
```

У відповіді має бути HTML-сторінка nginx. Параметр `--rm` видаляє тимчасовий Pod після завершення команди. Ця перевірка йде шляхом:

```mermaid
flowchart LR
    C[Тимчасовий curl Pod] -->|DNS: first-web.namespace.svc| S[Service ClusterIP]
    S --> P1[Готовий Pod nginx 1]
    S --> P2[Готовий Pod nginx 2]
```

Якщо тимчасовий Pod не може завантажити образ, перевірте повідомлення команди й зверніться до викладача щодо дозволеного образу для тестування. Не змінюйте Service на `NodePort` або `LoadBalancer` і не відкривайте порти у мережі без дозволу викладача: це може зробити застосунок доступним іншим системам.

| Спосіб | Звідки доступний застосунок | Для чого підходить |
|---|---|---|
| `kubectl port-forward` | З вашого комп'ютера, поки працює команда | Швидка локальна перевірка |
| `ClusterIP` Service | З Pod-ів усередині кластера | Стабільний внутрішній доступ між застосунками |

## Діагностика

| Симптом | Що перевірити |
|---|---|
| `kubectl` не підключається | `KUBECONFIG`, правильний контекст, VPN/мережа та доступність API |
| `Forbidden` | Чи має персональний обліковий запис потрібні права у namespace; якщо ні — зверніться до викладача |
| Pod у `ImagePullBackOff` | Назву образу, події `kubectl describe pod` та доступність registry |
| Service не має EndpointSlice адрес | Чи збігається `spec.selector` Service з labels Pod-ів і чи Pod-и готові |
| `curl` у контейнері не працює | Стан Pod-ів, Service і EndpointSlice; перевірте DNS-ім'я та порт |
| `port-forward` не відкривається | Чи вільний локальний порт 8080, чи команда все ще працює та чи Deployment готовий |

Корисні команди:

```bash
kubectl get all -n "$NAMESPACE"
kubectl get pods -n "$NAMESPACE" -o wide
kubectl get events -n "$NAMESPACE" --sort-by=.metadata.creationTimestamp
kubectl describe service first-web -n "$NAMESPACE"
```

## Завершення роботи

Після перевірки видаліть створені ресурси. Ці команди видаляють лише власний застосунок і namespace:

```bash
kubectl delete service first-web -n "$NAMESPACE"
kubectl delete deployment first-web -n "$NAMESPACE"
kubectl delete namespace "$NAMESPACE"
```

Видалення namespace прибирає всі ресурси всередині нього. Виконуйте останню команду лише для namespace, який створили ви для цього заняття. Якщо namespace заздалегідь створив викладач, не видаляйте його — приберіть лише свої Deployment і Service та дотримуйтеся його інструкцій.

## Самоперевірка

Переконайтеся, що можете без підказки пояснити:

1. Де зберігається kubeconfig і чому його не можна комітити до Git?
2. Чим Namespace відрізняється від окремого Kubernetes-кластера?
3. Як Deployment підтримує потрібну кількість Pod-ів?
4. Чому selector Service має збігатися з labels Pod-шаблону?
5. Чим локальний `port-forward` відрізняється від внутрішнього `ClusterIP` Service?
6. Чому `ClusterIP` доступний з Pod-а, але не напряму з вашого Mac?

## Що здати

Надайте викладачу:

- назву створеного namespace;
- файли `deployment.yaml` і `service.yaml`;
- вивід `kubectl get deployment,replicaset,pods,service -n "$NAMESPACE"`;
- коротке пояснення результату обох перевірок доступу;
- відповіді на запитання самоперевірки.

Перед здачею переконайтеся, що у файлах і звіті немає kubeconfig, токенів, паролів чи приватних ключів.
