# Jenkins — verificador de Pull Requests y despliegue al ambiente de pruebas

En los Pull Requests, Jenkins es un segundo par de ojos automático: cada vez
que alguien abre o actualiza un PR hacia `main`, Jenkins compila, corre las
pruebas y busca secretos filtrados o dependencias vulnerables. El resultado
aparece como un check en el propio Pull Request, y **ahí Jenkins sigue sin
desplegar nada**.

La decisión de mergear sigue siendo de un humano: GitHub exige además **al
menos 1 aprobación** antes de habilitar el botón de "Merge" (ver
"Branch protection" más abajo). Jenkins no aprueba ni decide nada por su
cuenta — solo valida y avisa, por el check en GitHub y por email.

Recién **después de un merge a `main`**, y solo si todas las etapas de
seguridad pasaron, Jenkins hace algo que en los PRs no hace: invoca
`scripts/deploy/desplegar.sh ci-deploy` para publicar esa versión en el
ambiente de pruebas de AWS (ver sección 6 más abajo). Un control de
seguridad que falle (tests, gitleaks, npm audit, Semgrep) bloquea esto
automáticamente, porque en un Pipeline declarativo las etapas siguientes no
corren si una etapa anterior falló — no hace falta lógica extra para eso.

## Por qué así (y no como en la entrega anterior)

El repo tenía un `Jenkinsfile` de una entrega previa que, al final del
pipeline, se conectaba por SSH a un servidor fijo y desplegaba ahí. Eso ya
no aplica: desde que migramos a AWS con Auto Scaling + Load Balancer + RDS
(ver `docs/despliegue-automatico.md`), no hay un servidor único al que
conectarse por SSH — las instancias de la app son efímeras y se
crean/destruyen solas. Por eso el despliegue actual no es "conectarse y
copiar archivos": es invocar el mismo script versionado en Git
(`desplegar.sh`) que ya se usa a mano, pasándole la versión exacta a
publicar — el script arma una nueva versión del Launch Template y deja que
el Auto Scaling Group reemplace las instancias solo.

## 1. Desplegar la instancia de Jenkins

Jenkins corre en su **propia EC2**, separada de las instancias de la app
(si se mezclaran, un *instance refresh* del Auto Scaling de la app borraría
la configuración de Jenkins).

```bash
cp scripts/jenkins/jenkins.env.example scripts/jenkins/jenkins.env   # completar MI_IP
bash scripts/jenkins/desplegar-jenkins.sh            # = verificar → red → jenkins → password
```

El security group solo deja entrar al puerto 8080 (panel de Jenkins) desde
tu propia IP (`MI_IP` en `jenkins.env`) — **no está abierto a internet**.
Por eso el Job de GitHub usa *polling* en vez de un webhook público (ver
paso 3): no hace falta que GitHub pueda alcanzar a Jenkins desde afuera.

Al final el script intenta mostrar la contraseña inicial de administrador
leyendo la consola de la instancia (puede tardar unos minutos en aparecer).
Si no aparece, el mensaje del script te da el comando manual para sacarla
por SSH/EC2 Instance Connect.

> **Esta instancia es persistente**, igual que la RDS de la app: no la
> destruyas entre pruebas o perdés toda la configuración de Jenkins (jobs,
> credenciales, historial). `scripts/jenkins/desplegar-jenkins.sh destruir`
> solo está pensado para cuando termines de verdad con el proyecto.
>
> La instancia usa una **IP elástica** (no la IP pública dinámica que AWS
> asigna por defecto): aunque se detenga y se vuelva a arrancar, la URL de
> Jenkins **no cambia**. La IP elástica sobrevive incluso a un `destruir`
> (se reutiliza en el próximo `jenkins`/`todo`); para liberarla del todo usá
> `desplegar-jenkins.sh liberar-ip`.

### Si Jenkins deja de responder: el Lab de AWS Academy detiene la instancia

Cuando se acaba el tiempo de la sesión del **Lab de AWS Academy** (o la
cerrás vos manualmente), AWS detiene automáticamente **todas** las
instancias EC2 de la cuenta, Jenkins incluida — queda en estado `stopped`,
no se borra nada. Esto es distinto a lo que pasa con la app: las instancias
de la app viven en un Auto Scaling Group y se vuelven a levantar solas; la
de Jenkins es una **instancia independiente**, así que nadie la reinicia
por vos. El resultado, en la práctica: cada vez que vuelvas a abrir el Lab
vas a tener que arrancarla a mano. Esto **no tiene relación con credenciales
vencidas de AWS CLI ni con espacio en disco** — es simplemente que la
instancia está apagada.

Para confirmar y arreglarlo:

```bash
bash scripts/jenkins/desplegar-jenkins.sh estado    # confirma que diga "stopped"
bash scripts/jenkins/desplegar-jenkins.sh iniciar   # la arranca y muestra la URL
```

`iniciar` es seguro de correr aunque Jenkins ya esté `running` (en ese caso
no hace nada, solo te avisa). Como usa la IP elástica, la URL sigue siendo
la misma de siempre.

## 2. Primer login y plugins

1. Entrá a `http://<IP>:8080`, pegá la contraseña inicial, instalá los
   plugins sugeridos.
2. Instalá además estos dos plugins (Manage Jenkins → Plugins → Available):
   - **GitHub Branch Source** — descubre PRs automáticamente y publica el
     resultado como check en cada uno.
   - **Email Extension Plugin** — para el `emailext` que usa el `Jenkinsfile`.
3. Configurá el email saliente en Manage Jenkins → System →
   Extended E-mail Notification: sos SMTP (ej. `smtp.gmail.com:587`, con
   una [contraseña de aplicación](https://myaccount.google.com/apppasswords)
   de Gmail, nunca tu contraseña normal) y el remitente. El destino
   (`carlos0tapi@gmail.com`) ya está en el `Jenkinsfile`.
4. Generá un Personal Access Token en GitHub (Settings → Developer settings
   → Fine-grained tokens) con permiso de lectura sobre el repo, y cargalo en
   Jenkins como credencial (Manage Jenkins → Credentials) — lo vas a usar en
   el paso 3.

## 3. Crear el Job (Multibranch Pipeline)

1. New Item → nombre `carta-digital` → tipo **Multibranch Pipeline**.
2. En "Branch Sources" → Add → **GitHub**: pegá la URL del repo y elegí la
   credencial del paso anterior.
3. En "Behaviours" dejá activo "Discover branches" y agregá
   **"Discover pull requests from forks"** (o "from origin" si el
   colaborador va a trabajar directo sobre el repo, sin fork).
4. En "Scan Multibranch Pipeline Triggers" activá **"Periodically if not
   otherwise run"**, cada 2-5 minutos. Esto reemplaza al webhook: Jenkins
   va a buscar PRs nuevos solo, sin que GitHub necesite alcanzarlo.
5. "Build Configuration" → by Jenkinsfile → `Jenkinsfile` (ya está en la
   raíz del repo).
6. Guardar. Jenkins va a escanear el repo, encontrar `main` y cualquier PR
   abierto, y correr el pipeline en cada uno.

## 4. Branch protection en GitHub

Una vez que corrió el pipeline al menos una vez sobre un Pull Request de
prueba, fijate en la pantalla de ese PR qué nombre exacto tiene el check
que publicó Jenkins (sección "Checks" al final del PR). Con eso:

```bash
bash scripts/jenkins/configurar-branch-protection.sh Cira-yt/carta-digital "<nombre-exacto-del-check>"
```

Esto exige, para poder mergear a `main`:
- que ese check esté en verde, y
- al menos 1 aprobación de otro colaborador.

Con `enforce_admins: false` (lo que configura el script por defecto), como
dueño del repo igual podés forzar el merge sin aprobación — útil mientras
probás en solitario. El script te deja el comando para activarlo (exigir la
regla también a los administradores) cuando sumes al colaborador.

**Importante:** GitHub no te deja aprobar tu propio Pull Request (no es una
configuración, es una restricción fija de la plataforma) — por eso el
bypass de administrador es necesario para probar el flujo solo.

## 5. Qué hace el pipeline, paso a paso

Ver el `Jenkinsfile` en la raíz del repo. Resumen:

1. Checkout del commit del PR (o de `main`, si el build es post-merge).
2. `npm ci` + `npm run build`, dentro de un contenedor `node:20-alpine`
   (Jenkins no necesita Node instalado, solo Docker).
3. Levanta un Postgres temporal (mismo patrón que `cmd_docker()` en
   `scripts/deploy/desplegar.sh`) y corre `npm test`.
4. `gitleaks` sobre el código del PR, buscando contraseñas o tokens
   filtrados por error (automatiza lo que al principio del proyecto
   hicimos a mano al auditar el historial de git).
5. `npm audit --omit=dev --audit-level=high` sobre las dependencias de
   producción.
6. `semgrep scan --config p/owasp-top-ten` sobre el código del PR: análisis
   estático (SAST) que busca patrones de riesgo de las categorías del
   [OWASP Top 10](https://owasp.org/www-project-top-ten/) que se pueden
   detectar leyendo el código (inyección, configuración insegura,
   criptografía débil, etc.). No sustituye una revisión completa del Top
   10 (hay categorías, como el control de acceso roto, que dependen del
   contexto de la app y no se detectan solo leyendo el código línea por
   línea — esas las cubren los tests de `npm test`), pero sí automatiza la
   parte que un escáner de este tipo puede cubrir.
7. **OWASP Dependency-Check** sobre las dependencias de producción: a
   diferencia de `npm audit` (rápido, específico para paquetes de npm, base
   de GitHub Advisory Database), este consulta la base NVD completa y
   genera un reporte **HTML** detallado — tabla de dependencias, qué CVE
   tiene cada una, severidad, puntaje CVSS y referencias — pensado como
   evidencia para mostrar, no solo como pass/fail. Por eso esta etapa **no
   hace fallar el build** por sí sola (puede dar falsos positivos por cómo
   identifica las librerías); el reporte igual se adjunta en HTML al email
   del paso 8, y un resumen de una línea (cuántas vulnerabilidades y de qué
   severidad) se agrega al cuerpo del correo.

   **Paso necesario, no solo una optimización** — la NVD cambió su
   política y ahora exige una API key para cualquier consulta a su base de
   CVEs, incluida la primera descarga. Sin la key, esta etapa no tiene
   datos para analizar y el reporte sale vacío (el `|| echo "..."` del
   `Jenkinsfile` evita que esto rompa el pipeline completo, pero el
   reporte en sí no sirve de nada sin la key). Es gratis y rápido de
   conseguir:
   1. Pedila en <https://nvd.nist.gov/developers/request-an-api-key>
      (llega por email, sin costo).
   2. En Jenkins: Manage Jenkins → System → "Global properties" → activar
      "Environment variables" → agregar `NVD_API_KEY` con el valor de la
      key.

   A propósito es una variable de entorno global y no un "credential" de
   Jenkins — así, aunque falte, nunca rompe el pipeline entero (solo deja
   esta etapa sin datos útiles, nunca bloquea el merge).

   **La primera corrida real necesita bastante memoria.** La primera vez
   que esta etapa corre (o si se borra el volumen `dependency-check-data`),
   tiene que descargar y procesar la base completa de la NVD — más de
   430.000 CVEs — y eso puede fallar con `OutOfMemoryError: Java heap
   space` en una instancia chica (`t3.small`, 2 GB de RAM), incluso
   subiendo el tamaño de la instancia, porque Java por defecto no usa toda
   la memoria disponible si no se le indica explícitamente. Por eso el
   `Jenkinsfile` le pasa `-e JAVA_OPTS="-Xmx4g"` al contenedor (ajustable
   sin tocar el código: variable de entorno global
   `DEPENDENCY_CHECK_JAVA_OPTS` en Jenkins, igual que `NVD_API_KEY`).

   Para que esta primera sincronización no falle, conviene agrandar
   temporalmente la instancia (por ejemplo a `t3.large`, 8 GB) solo para
   esa corrida:
   ```bash
   aws ec2 stop-instances --instance-ids <ID>
   aws ec2 wait instance-stopped --instance-ids <ID>
   aws ec2 modify-instance-attribute --instance-id <ID> --instance-type t3.large
   aws ec2 start-instances --instance-ids <ID>
   aws ec2 wait instance-running --instance-ids <ID>
   ```
   Una vez que la base de CVEs ya está descargada (queda guardada en el
   volumen `dependency-check-data`, sobrevive a reinicios), las próximas
   corridas son incrementales y mucho más livianas — ahí se puede volver a
   `t3.small` si se quiere.
8. Manda un email con el resultado, los archivos modificados y el link al
   log completo (y el reporte de Dependency-Check adjunto en HTML) — tanto
   si el build es de un PR (antes del merge) como si es de `main` (justo
   después de que alguien mergeó).
9. **Solo en builds de `main`** (nunca en un PR): despliega el commit que
   se acaba de mergear al ambiente de pruebas con
   `desplegar.sh ci-deploy pruebas "$GIT_COMMIT"`. El script espera a que
   haya instancias sanas en el Load Balancer y además confirma, pegándole a
   `/health` por la URL pública, que la versión que quedó respondiendo es
   exactamente ese commit (no una instancia vieja que todavía no terminó de
   reemplazarse). Si el despliegue o esa verificación fallan, el script
   termina con código de error y el build de `main` queda en rojo. Ver
   sección 6 para la configuración que esto necesita en Jenkins.

Si cualquiera de los pasos 2-6 falla, el pipeline termina en rojo, el check
del PR queda en rojo, y GitHub bloquea el botón de "Merge" aunque ya haya
una aprobación (el paso 7, Dependency-Check, es informativo y no bloquea
por sí solo — ver más arriba). Si falla cualquiera de esos pasos en un
build de `main` (post-merge), el paso 9 directamente no llega a correr:
no hace falta que nadie lo bloquee a mano.

## 6. Configurar el despliegue al ambiente de pruebas

Esto es configuración que hay que dejar lista **una sola vez** en la
instancia de Jenkins (no en el repo) para que el paso 9 funcione.

### 6.1 Actualizar la imagen de Jenkins (agrega `aws`, `jq` y `curl`)

El contenedor de Jenkins ya tenía `docker` instalado (para los pipelines que
levantan contenedores); ahora además necesita `aws-cli`, `jq` y `curl`,
porque `desplegar.sh` los usa directo (incluido `curl`, para confirmar por
`/health` que la versión publicada es la esperada). Si la instancia de
Jenkins ya estaba desplegada antes de este cambio, hay que instalarlos en
el contenedor que ya está corriendo (no hace falta recrear la instancia).
La imagen base de Jenkins no trae `curl` de fábrica, así que si solo
instalaste `awscli jq` en algún momento anterior, volvé a correr esto para
agregar el que falta:

```bash
docker exec -u root jenkins bash -c "apt-get update && apt-get install -y --no-install-recommends awscli jq curl && rm -rf /var/lib/apt/lists/*"
docker exec jenkins bash -c "aws --version && jq --version && curl --version"
```

Si en algún momento se recrea la instancia de Jenkins desde cero con
`scripts/jenkins/desplegar-jenkins.sh`, ya no hace falta este paso: el
`Dockerfile` que genera ese script ya incluye `awscli` y `jq`.

### 6.2 Dejar `deploy.env` en la instancia de Jenkins

`desplegar.sh` necesita el mismo `deploy.env` que ya usás a mano (tiene las
contraseñas de RDS, `SESSION_SECRET`, etc. — por eso nunca va al repo). Pero
el workspace de un build de Jenkins se vuelve a clonar en cada corrida, así
que no es un lugar persistente: hay que dejarlo en una ruta fija dentro de
`/var/jenkins_home` (esa carpeta sí persiste — es la misma que ya se usa
para la configuración y los plugins de Jenkins).

Conectado a la instancia de Jenkins (o copiando el archivo con `scp` si
tenés acceso SSH — `KEY_NAME` en `scripts/jenkins/jenkins.env`):

```bash
docker cp deploy.env jenkins:/var/jenkins_home/deploy.env
docker exec jenkins chmod 600 /var/jenkins_home/deploy.env
```

El `Jenkinsfile` ya apunta ahí (`CONFIG = '/var/jenkins_home/deploy.env'`
en la etapa de despliegue), así que no hay que tocar nada más.

### 6.3 Credenciales de AWS para Jenkins

El pipeline espera 3 "credentials" de tipo **Secret text** en Jenkins
(Manage Jenkins → Credentials → System → Global credentials → Add
Credentials), con estos IDs exactos:

| Credential ID | Valor |
|---|---|
| `aws-access-key-id` | Access Key ID |
| `aws-secret-access-key` | Secret Access Key |
| `aws-session-token` | Session Token |

**Importante sobre AWS Academy Learner Lab**: a diferencia de una cuenta de
AWS normal, en el Lab normalmente no se pueden crear usuarios IAM nuevos
(`iam:CreateUser` suele estar bloqueado) — solo existe el rol temporal que
ya usás vos mismo para correr `desplegar.sh` a mano (`voclabs`, con Access
Key + Secret + **Session Token**). La forma más simple y realista acá es
usar esas mismas 3 credenciales temporales en Jenkins (`aws configure` te
las muestra, o AWS Details → "AWS CLI" en el panel del Lab). La
contrapartida: son temporales y vencen cuando termina la sesión del Lab (lo
mismo que ya hace que la instancia de Jenkins se detenga sola), así que **hay
que volver a pegarlas en Jenkins cada vez que reiniciás el Lab**, igual que
ya hacés `aws configure` de nuevo en CloudShell.

Si tu Lab sí permite crear un usuario IAM propio para Jenkins (vale la pena
probar: no todos los Labs de Academy son igual de restrictivos), es
preferible — no vence, y se le puede dar permisos acotados a lo que
`desplegar.sh` realmente usa (EC2, Auto Scaling, ELBv2, RDS *describe*,
S3). En ese caso el `aws-session-token` queda vacío (el credential tiene
que existir igual, aunque sea con valor vacío, porque el `Jenkinsfile` lo
pide siempre).
