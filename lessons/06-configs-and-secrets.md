# Заняття 6. Pod-и, ConfigMaps, Secrets і діагностика

**Формат:** групове заняття з практичною демонстрацією, 2 аудиторні години. **Самостійна робота:** 4 години.

## Мета заняття

Зрозуміти, навіщо конфігурацію застосунку відокремлюють від container image, та навчитися передавати її в Deployment через ConfigMap і Secret, монтувати як файли, оновлювати й перевіряти. Відпрацювати базову інтерактивну діагностику контейнерів командами `kubectl exec` і `kubectl logs`.

## План на 2 години

| Час | Частина |
|---:|---|
| 0–10 хв | Повторення Pod, Deployment, Service та container image |
| 10–25 хв | ConfigMap і Secret: призначення, відмінності, обмеження |
| 25–45 хв | Збірка нового image, який читає конфігурацію з файлу |
| 45–70 хв | ConfigMap: створення, монтування, Deployment, перевірка й редагування |
| 70–95 хв | Secret: створення, монтування в окремий Deployment, контроль доступу |
| 95–112 хв | Практика `kubectl exec` і `kubectl logs`; пошук і виправлення помилок |
| 112–120 хв | Прибирання ресурсів і контрольні питання |

## 1. Що таке Pod

Pod — найменша одиниця розгортання в Kubernetes. Він може містити один чи кілька контейнерів, які:

- плануються на той самий вузол і мають спільний життєвий цикл;
- використовують спільний мережевий простір: у них одна IP-адреса Pod-а, а процеси можуть звертатися один до одного через `localhost`;
- можуть монтувати спільний том, якщо це описано у `spec.volumes` та `volumeMounts`.

Два контейнери в одному Pod — це не те саме, що дві репліки застосунку. Такий патерн підходить для контейнерів, яким потрібно тісно співпрацювати, наприклад основного процесу й sidecar-контейнера, що обробляє журнали.

```mermaid
flowchart LR
    subgraph POD[Pod: одна IP-адреса та спільний життєвий цикл]
      APP[Основний контейнер]
      SIDE[Допоміжний sidecar]
      APP <-->|localhost| SIDE
      VOL[(Спільний том)] --- APP
      VOL --- SIDE
    end
    POD --> NODE[Один worker-вузол]
```

## 2. Структура маніфесту

Маніфест — це декларативний опис ресурсу. Верхній рівень має чотири важливі частини:

| Поле | Призначення |
|---|---|
| `apiVersion` | Версія API групи, до якої належить ресурс |
| `kind` | Тип об'єкта, наприклад `Pod` |
| `metadata` | Ім'я, namespace, labels та інші metadata |
| `spec` | Бажана конфігурація ресурсу |

Приклад із ресурсами та probes:

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: web-demo
  labels:
    app: web-demo
spec:
  containers:
    - name: web
      image: nginx:stable
      ports:
        - name: http
          containerPort: 80
      resources:
        requests:
          cpu: 50m
          memory: 64Mi
        limits:
          cpu: 250m
          memory: 128Mi
      readinessProbe:
        httpGet:
          path: /
          port: http
        periodSeconds: 5
      livenessProbe:
        httpGet:
          path: /
          port: http
        periodSeconds: 10
```

Відступи визначають вкладеність. `containerPort` лише описує порт контейнера; він не створює зовнішній мережевий доступ. Label `app: web-demo` — це мітка для пошуку й групування ресурсів; вона має збігатися з selector-ом контролера або Service, якщо такі створюються.

## 3. Requests, limits і probes

- **Requests** — обсяг CPU/RAM, який планувальник враховує під час розміщення Pod-а. Якщо на вузлах немає вільного ресурсу згідно з requests, Pod може залишатися `Pending`.
- **Limits** — межа використання ресурсу контейнером. Перевищення memory limit може призвести до завершення контейнера; CPU limit зазвичай обмежує швидкість використання CPU.
- **Readiness probe** — визначає, чи готовий контейнер приймати трафік. Неготовий Pod не включається до звичайного обслуговування Service.
- **Liveness probe** — визначає, чи треба перезапустити контейнер, який Kubernetes вважає завислим або несправним.
- **Startup probe** — дає повільно стартуючій програмі час запуститися, перш ніж почнуть діяти liveness/readiness перевірки.

Невдала liveness probe може створити нескінченні перезапуски. Перевірка має відповідати реальному стану програми й мати коректні затримки, а не просто існувати в YAML.

## 4. Життєвий цикл і стани

```mermaid
stateDiagram-v2
    [*] --> Pending: прийнятий API
    Pending --> Running: призначений вузлу та контейнери стартують
    Pending --> Failed: помилка, яка не відновилась
    Running --> Succeeded: усі контейнери завершились успішно
    Running --> Failed: контейнер завершився з помилкою
    Succeeded --> [*]
    Failed --> [*]
```

Фаза Pod-а — лише загальний підсумок. Стани контейнерів і причини перезапуску дають детальнішу інформацію. Наприклад, `CrashLoopBackOff` зазвичай є причиною очікування/повторного запуску контейнера, а не окремою фазою Pod-а. Pod із фазою `Running` теж не обов'язково готовий приймати запити — для цього є readiness probe.

## 5. Діагностика: від симптому до доказу

```mermaid
flowchart TD
    SYM[Pod не працює як очікується] --> GET[kubectl get pod -o wide]
    GET -->|стан і вузол| DESC[kubectl describe pod]
    DESC -->|events, причина, умови| LOGS[kubectl logs]
    LOGS -->|помилка процесу?| YES[Перевірити конфігурацію/образ/ресурси]
    LOGS -->|контейнер перезапускався| PREV[kubectl logs --previous]
    YES --> FIX[Внести мінімальне виправлення]
    PREV --> FIX
    FIX --> VERIFY[Повторно перевірити стан і події]
```

Корисні команди:

```bash
kubectl apply -f pod.yaml
kubectl get pod web-demo -o wide
kubectl describe pod web-demo
kubectl logs web-demo
kubectl logs web-demo --previous
kubectl delete -f pod.yaml
```

При кількох контейнерах у Pod потрібно вказати `kubectl logs <pod> -c <container>`. `--previous` показує журнали попереднього екземпляра контейнера, якщо він перезапускався.

| Симптом | Що перевірити спочатку |
|---|---|
| `Pending` | Події `describe`: доступність ресурсів, відповідність вузлів, квоти |
| `ImagePullBackOff` | Назву/тег образу, доступність registry, права завантаження образу |
| `CrashLoopBackOff` | `logs --previous`, команду запуску, конфігурацію та probes |
| `Running`, але не Ready | Readiness probe та її події |

## Моя демонстрація

1. Змінити ConfigMap і показати оновлення сторінки без перезбирання image.
2. Через `kubectl exec` показати змонтований файл конфігурації.
3. Показати логи Deployment і пояснити різницю між `logs` та `exec`.
4. Створити Secret із демонстраційним, не чутливим значенням і змонтувати його в окремий Deployment.
5. Пояснити, чому Secret не можна вважати зашифрованим лише через Base64, і чому не можна виводити його значення в HTTP-відповідь чи журнали.

Змодельовану помилку виконувати лише у виданому навчальному namespace.

## Самостійна робота: управління Pod-ами

Виконати практичні завдання з ConfigMap і Secret наприкінці цього документа. Зберегти маніфести Deployment без реальних секретних значень; у звіті вказати команди перевірки файлів через `kubectl exec`, перегляду логів і редагування ConfigMap/Secret.

## Контроль засвоєння

Курсант пояснює, які дані зберігають у ConfigMap і Secret; монтує їх у Pod через Deployment; підтверджує доступність файлів командами `kubectl exec`; відрізняє перегляд логів від інтерактивного виконання команди; безпечно змінює конфігурацію і перевіряє результат.

## 6. ConfigMap і Secret: конфігурація окремо від image

Container image містить програму та її незмінні залежності. Значення, які відрізняються між курсантами, середовищами або запусками, краще передавати окремо. Тоді один і той самий image можна повторно використати з іншою конфігурацією, не перебудовуючи його.

| Об'єкт | Для яких даних | Приклади |
|---|---|---|
| **ConfigMap** | Нечутлива конфігурація | Ім'я курсанта, назва середовища, URL сервісу, параметри застосунку |
| **Secret** | Значення, які потрібно захищати доступом | Пароль, токен, приватний ключ, облікові дані для підключення |

Обидва об'єкти можна передати контейнеру як змінні середовища або змонтувати як файли. У цьому занятті використовуємо файли: кожен ключ стає окремим файлом у підключеному каталозі.

```mermaid
flowchart LR
    CM[ConfigMap<br/>student-lastname] -->|volume mount| APP1[Deployment з ConfigMap]
    SEC[Secret<br/>demo-token] -->|volume mount| APP2[Deployment із Secret]
    IMG[Один і той самий container image] --> APP1
    IMG --> APP2
    APP1 -->|показує не секретне значення| WEB[HTTP сторінка]
    APP2 -->|значення приховане| SAFE[Перевірка наявності файла]
```

### Важливо про Secret

- Значення Secret у Kubernetes API часто відображаються в Base64. **Base64 — це кодування, а не шифрування.**
- Secret не стає автоматично захищеним від користувачів, які мають широкі RBAC-права, доступ до вузла або право виконати команду в Pod-і.
- Шифрування Secret у сховищі etcd залежить від конфігурації кластера. Не припускайте, що воно ввімкнене.
- Не додавайте реальні секрети до Git, Dockerfile, образів, відкритих маніфестів, скриншотів або журналів.
- У цій практичній частині Secret міститиме лише фіктивне навчальне значення. Не використовуйте справжній пароль чи токен.
- Не виводьте значення Secret у вебсторінку. Клієнт, який може відкрити сторінку, тоді зможе прочитати й це значення.

## 7. Практична робота: один image, дві конфігурації

Зберіть простий вебзастосунок, який читає шлях до файла з конфігурацією. У першому Deployment файл буде змонтовано з ConfigMap, а прізвище відображатиметься на сторінці. У другому Deployment той самий image отримає змонтований Secret, але лише підтвердить наявність файла й **не показуватиме його вміст**.

### 7.1. Перевірити доступи й підготувати змінні

Підставте власну назву namespace, прізвище латиницею для тегу image, та ім'я власного акаунта registry:

```bash
export NAMESPACE=shevchenko
export LASTNAME='Shevchenko'
export IMAGE=docker.io/myregistryuser/l1b-config-demo:shevchenko-v1

kubectl config current-context
kubectl auth can-i create configmaps -n "$NAMESPACE"
kubectl auth can-i create secrets -n "$NAMESPACE"
kubectl auth can-i create deployments -n "$NAMESPACE"
kubectl auth can-i create pods/exec -n "$NAMESPACE"
kubectl auth can-i get pods/log -n "$NAMESPACE"
kubectl auth can-i create pods/portforward -n "$NAMESPACE"
docker version
```

У відповідь на шість перевірок RBAC очікується `yes`. Якщо доступу немає, попросіть викладача перевірити Role у вашому namespace — не намагайтеся обійти обмеження RBAC. Право читати Secret і виконувати команди в Pod-ах давайте лише для власного namespace та використовуйте у вправах фіктивне значення. Персональний kubeconfig не копіюйте до робочої теки та не додавайте до Git.

### 7.2. Створити й зібрати новий image

Створіть робочу теку:

```bash
mkdir -p l1b-config-demo
cd l1b-config-demo
```

Створіть `app.py`. Застосунок читає значення з файла **під час кожного HTTP-запиту**. Для звичайної конфігурації він показує прізвище; якщо `SHOW_VALUE` не дорівнює `true`, то лише перевіряє наявність файла й не читає його вміст.

```python
from html import escape
from http.server import BaseHTTPRequestHandler, HTTPServer
import os
from pathlib import Path


value_file = Path(os.environ["VALUE_FILE"])
show_value = os.getenv("SHOW_VALUE", "false").lower() == "true"


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path not in ("/", "/healthz"):
            self.send_error(404)
            return

        if not value_file.is_file():
            self.send_error(500, "configuration file is not mounted")
            return

        if self.path == "/healthz":
            body = b"ok\n"
        elif show_value:
            value = escape(value_file.read_text(encoding="utf-8").strip())
            body = (
                "<!doctype html><html lang='uk'><meta charset='utf-8'>"
                f"<h1>Вітаю, {value}!</h1></html>"
            ).encode("utf-8")
        else:
            body = (
                "<!doctype html><html lang='uk'><meta charset='utf-8'>"
                "<p>Файл Secret змонтовано. Значення не показується.</p></html>"
            ).encode("utf-8")

        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


HTTPServer(("0.0.0.0", 8080), Handler).serve_forever()
```

Створіть `Dockerfile`:

```dockerfile
FROM python:3.12-alpine
WORKDIR /app
COPY app.py .
EXPOSE 8080
CMD ["python", "/app/app.py"]
```

Зберіть image і опублікуйте його у registry, доступному вузлам кластера:

```bash
docker build -t "$IMAGE" .
docker image ls "$IMAGE"
docker login docker.io
docker push "$IMAGE"
```

Використовуйте окремий тег для власного образу. Не вставляйте registry token у команду, Dockerfile або Git. Якщо registry приватний, попросіть викладача налаштувати доступ вузлів до image.

### 7.3. ConfigMap: створити, змонтувати й перевірити

Створіть ConfigMap із прізвищем:

```bash
kubectl create configmap student-profile \
  -n "$NAMESPACE" \
  --from-literal=student-lastname="$LASTNAME"
kubectl describe configmap student-profile -n "$NAMESPACE"
```

Збережіть Deployment у `deployment-configmap.yaml`. У цьому прикладі ключ `student-lastname` буде файлом `/etc/l1b/config/student-lastname` усередині контейнера:

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: student-configmap
  labels:
    app: student-configmap
spec:
  replicas: 1
  selector:
    matchLabels:
      app: student-configmap
  template:
    metadata:
      labels:
        app: student-configmap
    spec:
      containers:
        - name: app
          image: docker.io/myregistryuser/l1b-config-demo:shevchenko-v1
          imagePullPolicy: IfNotPresent
          ports:
            - name: http
              containerPort: 8080
          env:
            - name: VALUE_FILE
              value: /etc/l1b/config/student-lastname
            - name: SHOW_VALUE
              value: "true"
          volumeMounts:
            - name: student-config
              mountPath: /etc/l1b/config
              readOnly: true
      volumes:
        - name: student-config
          configMap:
            name: student-profile
            items:
              - key: student-lastname
                path: student-lastname
```

Замініть `image` на власне значення `IMAGE`. Застосуйте маніфест і дочекайтеся готовності:

```bash
kubectl apply -n "$NAMESPACE" -f deployment-configmap.yaml
kubectl rollout status -n "$NAMESPACE" deployment/student-configmap
kubectl get pods -n "$NAMESPACE" -l app=student-configmap
```

### 7.4. `kubectl exec`: виконати команду в контейнері

`kubectl exec` запускає команду в уже запущеному контейнері. Це не те саме, що `kubectl logs`: команда не читає журнал, а працює всередині контейнера.

```bash
kubectl exec -n "$NAMESPACE" deployment/student-configmap -- \
  cat /etc/l1b/config/student-lastname
```

Для інтерактивної оболонки:

```bash
kubectl exec -it -n "$NAMESPACE" deployment/student-configmap -- sh
```

У shell контейнера виконайте `ls -l /etc/l1b/config`, прочитайте файл `cat /etc/l1b/config/student-lastname`, а потім завершіть оболонку командою `exit`. Для Pod-а з кількома контейнерами додайте `-c <назва-контейнера>`. Використовуйте `exec` для діагностики, не для постійної зміни контейнера: після заміни Pod-а ручні зміни зникнуть.

### 7.5. `kubectl logs`: переглянути вивід процесу

Застосунок пише стандартні HTTP-журнали у stdout/stderr контейнера. Перенаправте трафік до нього:

```bash
kubectl port-forward -n "$NAMESPACE" deployment/student-configmap 8080:8080
```

В іншому вікні перевірте сторінку й health endpoint:

```bash
curl http://127.0.0.1:8080/
curl http://127.0.0.1:8080/healthz
```

Зупиніть port-forward через `Ctrl+C`, а журнали перегляньте так:

```bash
kubectl logs -n "$NAMESPACE" deployment/student-configmap --since=5m
kubectl logs -f -n "$NAMESPACE" deployment/student-configmap
```

Зупиніть режим стеження через `Ctrl+C`. Для контейнера, що перезапускався, можна переглянути журнали попереднього екземпляра:

```bash
kubectl logs -n "$NAMESPACE" deployment/student-configmap --previous
```

У Deployment із кількома контейнерами вкажіть `-c <назва-контейнера>`. `--previous` працює лише тоді, коли для контейнера є попередній екземпляр.

### 7.6. Відредагувати ConfigMap і перевірити оновлення

Відкрийте ConfigMap у редакторі:

```bash
kubectl edit configmap student-profile -n "$NAMESPACE"
```

Змініть значення `student-lastname`, збережіть файл і дочекайтеся оновлення змонтованого файла. Перевірте його всередині контейнера та повторно відкрийте сторінку:

```bash
kubectl exec -n "$NAMESPACE" deployment/student-configmap -- \
  cat /etc/l1b/config/student-lastname
kubectl port-forward -n "$NAMESPACE" deployment/student-configmap 8080:8080
```

В іншому вікні:

```bash
curl http://127.0.0.1:8080/
```

У цьому навчальному застосунку значення читається з файла під час кожного запиту, тому після оновлення змонтованого файла сторінка відображає нове значення без перезбирання image. Оновлення змонтованого ConfigMap може з'явитися із затримкою. Якщо застосунок читає файл лише під час старту, йому може знадобитися перезапуск Pod-ів. ConfigMap, підключений через `subPath`, не отримує автоматичних оновлень у запущеному контейнері. Змінні середовища з ConfigMap також не змінюються в уже запущеному процесі.

### 7.7. Secret: змонтувати в окремий Deployment

Підготуйте файл із фіктивним значенням для навчання. Воно не має бути справжнім паролем, ключем чи токеном:

```bash
umask 077
touch .gitignore
grep -qxF 'demo-token.txt' .gitignore || printf '%s\n' 'demo-token.txt' >> .gitignore
printf '%s' 'demo-only-not-a-real-secret' > demo-token.txt
```

Створіть Secret із локального файла, не виводячи його значення в маніфест:

```bash
kubectl create secret generic student-private \
  -n "$NAMESPACE" \
  --from-file=demo-token=./demo-token.txt
kubectl describe secret student-private -n "$NAMESPACE"
```

У `deployment-secret.yaml` створіть другий Deployment із тим самим image. Тут `SHOW_VALUE` дорівнює `"false"`: застосунок лише перевіряє наявність змонтованого файла й не показує його в HTTP-відповіді.

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: student-secret
  labels:
    app: student-secret
spec:
  replicas: 1
  selector:
    matchLabels:
      app: student-secret
  template:
    metadata:
      labels:
        app: student-secret
    spec:
      containers:
        - name: app
          image: docker.io/myregistryuser/l1b-config-demo:shevchenko-v1
          imagePullPolicy: IfNotPresent
          ports:
            - name: http
              containerPort: 8080
          env:
            - name: VALUE_FILE
              value: /etc/l1b/secret/demo-token
            - name: SHOW_VALUE
              value: "false"
          volumeMounts:
            - name: student-secret
              mountPath: /etc/l1b/secret
              readOnly: true
      volumes:
        - name: student-secret
          secret:
            secretName: student-private
            items:
              - key: demo-token
                path: demo-token
```

Замініть `image` на власне значення `IMAGE`, застосуйте маніфест і дочекайтеся готовності:

```bash
kubectl apply -n "$NAMESPACE" -f deployment-secret.yaml
kubectl rollout status -n "$NAMESPACE" deployment/student-secret
kubectl get pods -n "$NAMESPACE" -l app=student-secret
```

Переконайтеся, що файл змонтовано:

```bash
kubectl exec -n "$NAMESPACE" deployment/student-secret -- \
  test -r /etc/l1b/secret/demo-token
echo $?
```

Код `0` означає, що файл доступний для читання. Для короткої демонстрації викладачу можна прочитати **лише фіктивне навчальне значення** командою `kubectl exec ... -- cat /etc/l1b/secret/demo-token`; ніколи не переносіть цей приклад на справжні облікові дані й не додавайте їх до звіту.

Перевірте HTTP-відповідь: сторінка має підтвердити монтування, але не розкривати значення Secret.

```bash
kubectl port-forward -n "$NAMESPACE" deployment/student-secret 8081:8080
```

В іншому вікні:

```bash
curl http://127.0.0.1:8081/
```

Зупиніть port-forward. Не використовуйте `kubectl logs` для друку значення Secret. У цій реалізації застосунок не читає значення Secret і не записує його до журналу.

### 7.8. Редагування Secret і безпечна перевірка

Для демонстраційного Secret відкрийте редактор:

```bash
kubectl edit secret student-private -n "$NAMESPACE"
```

У маніфесті Secret поле `stringData` приймає звичайний текст під час створення/оновлення, а Kubernetes зберігає його в полі `data` у Base64. Для цієї вправи змініть або додайте ключ `demo-token` у `stringData` на інше фіктивне значення, наприклад `demo-only-updated`; збережіть зміни. Не вставляйте реальні секрети в спільний екран або запис заняття.

Після оновлення перевірте, що змонтований файл доступний. Оновлення projected volume може бути не миттєвим:

```bash
kubectl exec -n "$NAMESPACE" deployment/student-secret -- \
  test -r /etc/l1b/secret/demo-token
echo $?
```

Процеси, які читають Secret лише під час запуску, можуть вимагати перезапуску Pod-а після зміни конфігурації. У реальних системах оновлюйте секрети через контрольований секрет-менеджмент або захищений процес доставки, а не збереженням значень у відкритому репозиторії.

### 7.9. Завершення та звіт

Видаліть ресурси лише у власному namespace. Локальний файл із фіктивним значенням також видаліть:

```bash
kubectl delete deployment student-configmap student-secret -n "$NAMESPACE"
kubectl delete configmap student-profile secret student-private -n "$NAMESPACE"
rm -f demo-token.txt
```

Не додавайте `demo-token.txt`, персональний kubeconfig або будь-які реальні секрети до Git. До звіту додайте:

1. `app.py`, `Dockerfile` і назву з тегом зібраного image.
2. Маніфести двох Deployment-ів без чутливих значень.
3. Доказ, що сторінка з ConfigMap показує прізвище й оновлюється після зміни ConfigMap.
4. Доказ, що Secret змонтовано, але його значення не показується через HTTP і не потрапляє в логи.
5. Приклади використання `kubectl exec` і `kubectl logs` та пояснення різниці між ними.
6. Короткі відповіді: які дані зберігати в ConfigMap, які — в Secret; чому Base64 не є шифруванням; коли оновлення змонтованого файла буде видно застосунку.
