// Pipeline de CI (2da parte del proyecto): Jenkins es un VERIFICADOR, no un
// desplegador. Corre en cada Pull Request hacia main (y de nuevo, mas liviano,
// despues de cada merge a main) y reporta el resultado como check del PR.
//
// El merge en si lo decide GitHub: ademas de este check en verde, la rama
// main exige al menos 1 aprobacion humana (branch protection, ver
// docs/jenkins.md). Jenkins no aprueba ni bloquea el merge por si mismo, ni
// despliega nada automaticamente — eso es deliberado, ver docs/jenkins.md.
//
// Requiere un Job tipo "Multibranch Pipeline" con el plugin GitHub Branch
// Source (Discover branches + Discover pull requests): asi cada build se
// publica solo como check en el Pull Request correspondiente, sin codigo
// adicional en este Jenkinsfile. El disparador es "Periodically if not
// otherwise run" (polling), no un webhook publico — Jenkins no necesita
// quedar expuesto a internet para esto (ver docs/jenkins.md).

// ---------------------------------------------------------------------------
// Plantilla HTML del correo de evidencia.
//
// Reemplaza el cuerpo de texto plano que generaba por defecto el plugin
// email-ext (seguimos usando ese plugin — el paso emailext() de mas abajo —
// solo cambia el contenido del correo, no como se envia). Pensada para
// quedar como evidencia documental de los controles de seguridad del
// pipeline: cada uno de los 5 controles muestra a que estandar corresponde
// (OWASP ASVS / OWASP Top 10), y se agrega un bloque con el marco normativo
// chileno aplicable (Ley 21.663 de Ciberseguridad y Ley 19.628 de proteccion
// de datos). El correo documenta el control aplicado, no "certifica"
// cumplimiento legal — eso no corresponde afirmarlo automaticamente.
//
// NOTA PARA LA PRIMERA CORRIDA: si Jenkins corta el build con un error tipo
// "Scripts not permitted to use ..." (RejectedAccessException), es el
// sandbox de Groovy pidiendo aprobar un metodo la primera vez que se usa
// (p.ej. SimpleDateFormat). Se soluciona una sola vez en
// Manage Jenkins -> In-process Script Approval -> Approve.
// ---------------------------------------------------------------------------

// Mapea el nombre de cada stage de seguridad al control que representa en el
// correo (en el mismo orden en que corren en el pipeline). "Despliegue en AWS"
// no es un control de seguridad: si falla ahi, los 5 controles ya pasaron.
def ETAPA_DESPLIEGUE = 'Despliegue en AWS (ambiente de pruebas)'

def controlesPipeline() {
  return [
    [stage: 'Instalar dependencias y build',
     nombre: 'Compilación del proyecto',
     detalle: 'El código fuente (TypeScript/React) compila sin errores.',
     norma: 'ASVS V14 — Configuración'],
    [stage: 'Tests (con Postgres temporal)',
     nombre: 'Pruebas automatizadas',
     detalle: '28 pruebas, incluidas inicio de sesión, permisos de administrador y límites de intentos.',
     norma: 'ASVS V2 / V4 — Autenticación y control de acceso'],
    [stage: 'Seguridad: secretos filtrados (gitleaks)',
     nombre: 'Secretos filtrados (gitleaks)',
     detalle: 'Se revisó el código en busca de contraseñas o claves expuestas por error.',
     norma: 'ASVS V6 — Criptografía y manejo de secretos'],
    [stage: 'Seguridad: dependencias vulnerables (npm audit)',
     nombre: 'Dependencias vulnerables (npm audit)',
     detalle: 'Librerías externas usadas por el proyecto, contrastadas contra vulnerabilidades conocidas.',
     norma: 'ASVS V1 — Gestión de componentes'],
    [stage: 'Seguridad: OWASP Top 10 (Semgrep)',
     nombre: 'Patrones OWASP Top 10 (Semgrep)',
     detalle: 'Búsqueda estática de errores comunes: inyección, configuración insegura, etc.',
     norma: 'OWASP Top 10 2021'],
  ]
}

def envoltorioHtml(String contenido, String preheader, String buildUrl, String commit) {
  def ink = '#111A2E'
  def paper = '#F4F5F3'
  def card = '#FFFFFF'
  def muted = '#5B6472'
  def sans = "Arial, Helvetica, 'Segoe UI', sans-serif"
  return """<!DOCTYPE html>
<html lang="es-CL">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>Carta Digital — Evidencia de verificación</title>
</head>
<body style="margin:0; padding:0; background-color:${paper}; font-family:${sans};">
  <div style="display:none; max-height:0; overflow:hidden; opacity:0;">${preheader}</div>
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background-color:${paper};">
    <tr>
      <td align="center" style="padding:32px 16px;">
        <table role="presentation" width="640" cellpadding="0" cellspacing="0" style="width:640px; max-width:100%; background-color:${card};">
          ${contenido}
        </table>
        <table role="presentation" width="640" cellpadding="0" cellspacing="0" style="width:640px; max-width:100%;">
          <tr>
            <td style="padding:20px 24px 0 24px; font-family:${sans}; font-size:12px; line-height:18px; color:${muted}; text-align:center;">
              Este correo se genera automáticamente al final de cada verificación del pipeline de Carta Digital y queda archivado como evidencia del proceso.<br>
              Build: ${buildUrl} · Commit: ${commit}
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>
"""
}

def franjaSuperiorHtml(String badgeTexto, String badgeColor, String badgeBg) {
  def ink = '#111A2E'
  def sans = "Arial, Helvetica, 'Segoe UI', sans-serif"
  def serif = "Georgia, 'Times New Roman', Times, serif"
  return """
          <tr>
            <td style="background-color:${ink}; padding:28px 32px 24px 32px;">
              <table role="presentation" width="100%" cellpadding="0" cellspacing="0">
                <tr>
                  <td style="font-family:${serif}; font-size:22px; color:#FFFFFF; letter-spacing:0.3px;">
                    Carta Digital
                  </td>
                  <td align="right">
                    <span style="display:inline-block; font-family:${sans}; font-size:12px; font-weight:bold; color:${badgeColor}; background-color:${badgeBg}; padding:6px 12px; border-radius:3px;">
                      ${badgeTexto}
                    </span>
                  </td>
                </tr>
              </table>
              <div style="font-family:${sans}; font-size:13px; color:#AEB6C7; margin-top:6px;">
                Evidencia de verificación automática de seguridad — pipeline CI/CD
              </div>
            </td>
          </tr>
"""
}

def filaMetaHtml(String ambito, String fecha) {
  def muted = '#5B6472'
  def line = '#E1E4E8'
  def sans = "Arial, Helvetica, 'Segoe UI', sans-serif"
  return """
          <tr>
            <td style="padding:18px 32px 18px 32px; font-family:${sans}; font-size:13px; color:${muted}; border-bottom:1px solid ${line};">
              ${ambito} &nbsp;·&nbsp; ${fecha}
            </td>
          </tr>
"""
}

def bloqueResumenHtml(String cuerpoHtml, String colorTitulo, String titulo) {
  def ink = '#111A2E'
  def text = '#1E2430'
  def sans = "Arial, Helvetica, 'Segoe UI', sans-serif"
  def serif = "Georgia, 'Times New Roman', Times, serif"
  return """
          <tr>
            <td style="padding:24px 32px 0 32px;">
              <div style="font-family:${serif}; font-size:18px; color:${colorTitulo}; margin-bottom:8px;">${titulo}</div>
              <div style="font-family:${sans}; font-size:14px; line-height:21px; color:${text};">
                ${cuerpoHtml}
              </div>
            </td>
          </tr>
"""
}

def checklistHtml(List controles) {
  def ink = '#111A2E'
  def text = '#1E2430'
  def muted = '#5B6472'
  def line = '#E1E4E8'
  def brass = '#8A6A1D'
  def green = '#15724F'
  def red = '#AA3420'
  def gris = '#8A94A3'
  def sans = "Arial, Helvetica, 'Segoe UI', sans-serif"
  def serif = "Georgia, 'Times New Roman', Times, serif"

  def filas = ''
  for (c in controles) {
    def estado = c.estado ?: 'ok'
    def marca = '✓'
    def color = green
    if (estado == 'fail') { marca = '✕'; color = red }
    else if (estado == 'pendiente') { marca = '–'; color = gris }
    def nota = estado == 'pendiente' ? ' (no se alcanzó a evaluar: el pipeline se detuvo antes)' : ''
    filas += """
                <tr>
                  <td width="28" valign="top" style="padding:10px 0; border-top:1px solid ${line};">
                    <span style="display:inline-block; width:20px; height:20px; line-height:20px; text-align:center; border-radius:50%; background-color:${color}; color:#FFFFFF; font-family:${sans}; font-size:12px; font-weight:bold;">${marca}</span>
                  </td>
                  <td valign="top" style="padding:10px 0; border-top:1px solid ${line};">
                    <div style="font-family:${sans}; font-size:14px; font-weight:bold; color:${text};">${c.nombre}${nota}</div>
                    <div style="font-family:${sans}; font-size:13px; color:${muted}; margin-top:2px;">${c.detalle}</div>
                    <div style="font-family:${sans}; font-size:11px; color:${brass}; margin-top:4px;">${c.norma}</div>
                  </td>
                </tr>
"""
  }
  return """
          <tr>
            <td style="padding:20px 32px 0 32px;">
              <div style="font-family:${serif}; font-size:16px; color:${ink}; margin-bottom:4px;">Controles verificados</div>
              <table role="presentation" width="100%" cellpadding="0" cellspacing="0">
                ${filas}
              </table>
            </td>
          </tr>
"""
}

def bloqueDependenciasHtml(String depTotal, String depDetalle, String nota) {
  def text = '#1E2430'
  def green = '#15724F'
  def greenBg = '#E9F5EF'
  def brass = '#8A6A1D'
  def brassBg = '#FBF4E3'
  def sans = "Arial, Helvetica, 'Segoe UI', sans-serif"
  def esCero = (depTotal == '0')
  def color = esCero ? green : brass
  def bg = esCero ? greenBg : brassBg
  return """
          <tr>
            <td style="padding:20px 32px 0 32px;">
              <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background-color:${bg}; border-radius:3px;">
                <tr>
                  <td style="padding:14px 16px; font-family:${sans}; font-size:13px; color:${text};">
                    <strong style="color:${color};">Dependencias externas:</strong>
                    ${depTotal} vulnerabilidad(es) conocida(s) (${depDetalle})${nota}.
                    Reporte completo (OWASP Dependency-Check) adjunto en HTML. Este control es informativo y no bloquea el merge por sí solo.
                  </td>
                </tr>
              </table>
            </td>
          </tr>
"""
}

def bloqueArchivosHtml(String listaArchivosHtml) {
  def ink = '#111A2E'
  def text = '#1E2430'
  def line = '#E1E4E8'
  def mono = "'Courier New', Courier, monospace"
  def serif = "Georgia, 'Times New Roman', Times, serif"
  return """
          <tr>
            <td style="padding:20px 32px 0 32px;">
              <div style="font-family:${serif}; font-size:16px; color:${ink}; margin-bottom:6px;">Archivos modificados</div>
              <div style="font-family:${mono}; font-size:12px; line-height:19px; color:${text}; background-color:#F7F7F5; border:1px solid ${line}; border-radius:3px; padding:10px 12px;">
                ${listaArchivosHtml}
              </div>
            </td>
          </tr>
"""
}

def bloqueNormativoHtml() {
  def line = '#E1E4E8'
  def muted = '#5B6472'
  def brass = '#8A6A1D'
  def sans = "Arial, Helvetica, 'Segoe UI', sans-serif"
  def serif = "Georgia, 'Times New Roman', Times, serif"
  return """
          <tr>
            <td style="padding:22px 32px 0 32px;">
              <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="border:1px solid ${line}; border-left:3px solid ${brass};">
                <tr>
                  <td style="padding:14px 16px;">
                    <div style="font-family:${serif}; font-size:14px; color:${brass}; margin-bottom:6px;">Marco normativo de referencia</div>
                    <div style="font-family:${sans}; font-size:12px; line-height:19px; color:${muted};">
                      Este registro sirve como evidencia documental de las verificaciones de seguridad aplicadas antes de cada despliegue, en línea con los controles de gestión de riesgo que exige la <strong>Ley N° 21.663</strong> (Marco de Ciberseguridad e Infraestructura Crítica) y con el deber de protección de datos personales de la <strong>Ley N° 19.628</strong>. Los controles técnicos se apoyan en <strong>OWASP ASVS</strong> y <strong>OWASP Top 10</strong> como estándares de referencia internacional citados habitualmente por el CSIRT Nacional. Este correo documenta el control aplicado; no constituye una certificación de cumplimiento legal.
                    </div>
                  </td>
                </tr>
              </table>
            </td>
          </tr>
"""
}

def bloqueTecnicoHtml(String alcanceLabel, String resultadoLabel, String resultadoColor, String commit, String buildUrl) {
  def ink = '#111A2E'
  def text = '#1E2430'
  def line = '#E1E4E8'
  def mono = "'Courier New', Courier, monospace"
  def serif = "Georgia, 'Times New Roman', Times, serif"
  return """
          <tr>
            <td style="padding:22px 32px 0 32px;">
              <div style="font-family:${serif}; font-size:16px; color:${ink}; margin-bottom:6px;">Detalle técnico</div>
              <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="font-family:${mono}; font-size:12px; color:${text}; background-color:#F7F7F5; border:1px solid ${line}; border-radius:3px;">
                <tr><td style="padding:10px 12px; border-bottom:1px solid ${line};">Resultado&nbsp;&nbsp;&nbsp;<span style="color:${resultadoColor};">${resultadoLabel}</span></td></tr>
                <tr><td style="padding:10px 12px; border-bottom:1px solid ${line};">Alcance&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;${alcanceLabel}</td></tr>
                <tr><td style="padding:10px 12px; border-bottom:1px solid ${line};">Commit&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;${commit}</td></tr>
                <tr><td style="padding:10px 12px;">Log completo&nbsp;<a href="${buildUrl}console" style="color:${text};">${buildUrl}console</a></td></tr>
              </table>
            </td>
          </tr>
"""
}

def pieBotonHtml(String texto, String href, String color) {
  def sans = "Arial, Helvetica, 'Segoe UI', sans-serif"
  return """
          <tr>
            <td style="padding:24px 32px 32px 32px;" align="left">
              <a href="${href}" style="display:inline-block; font-family:${sans}; font-size:13px; font-weight:bold; color:#FFFFFF; background-color:${color}; padding:10px 18px; text-decoration:none; border-radius:3px;">${texto}</a>
            </td>
          </tr>
"""
}

pipeline {
  agent any

  options {
    timestamps()
    disableConcurrentBuilds()
  }

  environment {
    IMAGEN_NODE = 'node:20-alpine'
    RED_PRUEBA  = "ci-${env.BUILD_TAG}"
    DB_PRUEBA   = "ci-db-${env.BUILD_TAG}"
  }

  stages {
    stage('Checkout') {
      steps { checkout scm }
    }

    stage('Instalar dependencias y build') {
      steps {
        sh '''
          docker run --rm -v "$WORKSPACE:/app" -w /app "$IMAGEN_NODE" \
            sh -c "npm ci && npm run build"
        '''
      }
      post {
        failure { script { env.ETAPA_FALLIDA = env.STAGE_NAME } }
      }
    }

    stage('Tests (con Postgres temporal)') {
      steps {
        sh '''
          docker network create "$RED_PRUEBA"
          docker run -d --name "$DB_PRUEBA" --network "$RED_PRUEBA" \
            -e POSTGRES_DB=carta_digital_test -e POSTGRES_USER=carta_test \
            -e POSTGRES_PASSWORD=jenkins_test_only_2026 postgres:17-alpine
          for i in $(seq 1 30); do
            docker exec "$DB_PRUEBA" pg_isready -U carta_test -d carta_digital_test >/dev/null 2>&1 && break
            sleep 2
          done
          docker run --rm --network "$RED_PRUEBA" -v "$WORKSPACE:/app" -w /app \
            -e TEST_PGHOST="$DB_PRUEBA" "$IMAGEN_NODE" npm test
        '''
      }
      post {
        always {
          sh 'docker rm -f "$DB_PRUEBA" >/dev/null 2>&1 || true; docker network rm "$RED_PRUEBA" >/dev/null 2>&1 || true'
        }
        failure { script { env.ETAPA_FALLIDA = env.STAGE_NAME } }
      }
    }

    stage('Seguridad: secretos filtrados (gitleaks)') {
      steps {
        sh '''
          docker run --rm -v "$WORKSPACE:/repo" zricethezav/gitleaks:latest \
            detect --source=/repo --no-git -v
        '''
      }
      post {
        failure { script { env.ETAPA_FALLIDA = env.STAGE_NAME } }
      }
    }

    stage('Seguridad: dependencias vulnerables (npm audit)') {
      steps {
        sh '''
          docker run --rm -v "$WORKSPACE:/app" -w /app "$IMAGEN_NODE" \
            npm audit --omit=dev --audit-level=high
        '''
      }
      post {
        failure { script { env.ETAPA_FALLIDA = env.STAGE_NAME } }
      }
    }

    stage('Seguridad: OWASP Top 10 (Semgrep)') {
      steps {
        sh '''
          docker run --rm -v "$WORKSPACE:/src" returntocorp/semgrep:latest \
            semgrep scan --config p/owasp-top-ten --config p/javascript --config p/security-audit --error --metrics=off /src
        '''
      }
      post {
        failure { script { env.ETAPA_FALLIDA = env.STAGE_NAME } }
      }
    }

    // Complementa a npm audit (arriba): npm audit es rapido y especifico
    // para paquetes de npm; esta etapa consulta la base NVD completa y
    // genera un reporte HTML/JSON detallado por cada hallazgo (CVE,
    // severidad, CVSS) que se adjunta al email al final del pipeline (ver
    // el bloque "post" mas abajo) — pensado para usarse como evidencia,
    // no solo como pass/fail. A diferencia de las otras etapas de
    // seguridad, esta NO hace fallar el build por si sola (Dependency-Check
    // puede marcar falsos positivos por como identifica las librerias): si
    // mas adelante se quiere que tambien bloquee el merge, se le puede
    // agregar el flag --failOnCVSS <puntaje> mas abajo.
    //
    // IMPORTANTE: la NVD_API_KEY (ver docs/jenkins.md) NO es solo una
    // optimizacion de velocidad — desde que la NVD exige la key para
    // cualquier consulta (incluida la primera descarga de su base de
    // CVEs), sin ella esta etapa literalmente no tiene datos para
    // analizar. El "|| true" de abajo evita que esto tumbe el pipeline
    // completo (consistente con que esta etapa es informativa), pero
    // sin la key el reporte va a salir vacio o directamente no se va a
    // generar — no es un bug, es la etapa degradando con gracia.
    stage('Seguridad: reporte de dependencias (OWASP Dependency-Check)') {
      steps {
        sh '''
          rm -rf reporte-dependencias && mkdir -p reporte-dependencias
          NVD_ARGS=""
          if [ -n "${NVD_API_KEY:-}" ]; then
            NVD_ARGS="--nvdApiKey $NVD_API_KEY"
          fi
          # IMPORTANTE: por defecto, el contenedor de Dependency-Check NO usa
          # toda la RAM que la instancia tenga libre — la JVM, sin -Xmx
          # explicito, solo toma una fraccion (ergonomia por defecto, ~25%
          # de lo que ve el contenedor). Eso causaba un OutOfMemoryError al
          # construir la base completa de CVEs la primera vez (430 mil+
          # registros), incluso en una instancia con mas memoria. Se puede
          # ajustar sin tocar el Jenkinsfile con la misma variable global de
          # Jenkins que NVD_API_KEY (Manage Jenkins -> System -> Global
          # properties -> Environment variables -> DEPENDENCY_CHECK_JAVA_OPTS).
          docker run --rm \
            -e JAVA_OPTS="${DEPENDENCY_CHECK_JAVA_OPTS:--Xmx4g}" \
            -v "$WORKSPACE:/src" \
            -v dependency-check-data:/usr/share/dependency-check/data \
            owasp/dependency-check:latest \
            --scan /src --out /src/reporte-dependencias \
            --format HTML --format JSON \
            --project "Carta Digital" \
            --exclude "**/node_modules/**" \
            $NVD_ARGS || echo "OWASP Dependency-Check no pudo terminar (ver log arriba) — no bloquea el pipeline, es informativo."
        '''
      }
      post {
        always {
          archiveArtifacts artifacts: 'reporte-dependencias/*', allowEmptyArchive: true
        }
      }
    }

    // Esta etapa es la única diferencia real con el resto del pipeline: las
    // anteriores corren siempre (en cada PR y en cada build de main) y son
    // solo de VERIFICACIÓN; esta además DESPLIEGA, y por eso:
    //   - Solo corre en builds de la rama main (post-merge), nunca en un PR
    //     todavía sin aprobar/mergear — "when { branch 'main' }".
    //   - Solo se llega a ejecutar si TODAS las etapas anteriores pasaron:
    //     es el comportamiento por defecto de un Pipeline declarativo
    //     (si una etapa falla, las siguientes no corren), así que un
    //     control de seguridad que falle (Tests, gitleaks, npm audit,
    //     Semgrep) bloquea el despliegue sin necesidad de lógica adicional.
    //   - Invoca el script versionado en Git (scripts/deploy/desplegar.sh),
    //     nunca pasos sueltos: Jenkins decide SI desplegar, el script decide
    //     CÓMO.
    stage('Despliegue en AWS (ambiente de pruebas)') {
      when { branch 'main' }
      environment {
        // deploy.env tiene contraseñas (nunca va al repo, ver .gitignore):
        // vive en el host de Jenkins, en una ruta persistente dentro de
        // jenkins_home (sobrevive a reinicios del contenedor/la instancia),
        // no en el workspace (que se vuelve a clonar en cada build).
        CONFIG = '/var/jenkins_home/deploy.env'
      }
      steps {
        withCredentials([
          string(credentialsId: 'aws-access-key-id',     variable: 'AWS_ACCESS_KEY_ID'),
          string(credentialsId: 'aws-secret-access-key', variable: 'AWS_SECRET_ACCESS_KEY'),
          string(credentialsId: 'aws-session-token',     variable: 'AWS_SESSION_TOKEN')
        ]) {
          sh 'bash scripts/deploy/desplegar.sh ci-deploy pruebas "$GIT_COMMIT"'
        }
      }
      post {
        failure { script { env.ETAPA_FALLIDA = ETAPA_DESPLIEGUE } }
      }
    }
  }

  post {
    always {
      script {
        // CHANGE_ID solo existe en builds de Pull Request (lo define el
        // plugin GitHub Branch Source). Si no esta seteado, este build es
        // de la propia rama main — osea, corrio DESPUES de un merge.
        def esPR = env.CHANGE_ID != null
        def alcance = esPR
          ? "el Pull Request #${env.CHANGE_ID} (de la rama '${env.CHANGE_BRANCH}' hacia '${env.CHANGE_TARGET}')"
          : "la rama '${env.BRANCH_NAME}' (recien actualizada por un merge)"

        def cambios = sh(
          script: esPR
            ? "git diff --name-only origin/${env.CHANGE_TARGET}...HEAD 2>/dev/null || true"
            : "git diff --name-only HEAD~1 HEAD 2>/dev/null || true",
          returnStdout: true
        ).trim()
        def listaArchivosHtml = cambios
          ? cambios.readLines().collect { it.replaceAll('&', '&amp;').replaceAll('<', '&lt;') }.join('<br>')
          : '(no se detectaron archivos modificados)'

        def paso = currentBuild.currentResult == 'SUCCESS'

        // Resumen del reporte de OWASP Dependency-Check (una linea,
        // "<total>|<severidad: cantidad, ...>") para mostrar en el cuerpo
        // del email sin tener que abrir el adjunto HTML. Si la etapa no
        // llego a correr (ej. fallo algo antes), igual se intenta leer el
        // reporte por si quedo de un intento anterior; si no hay nada,
        // el script de resumen avisa "el reporte no se generó".
        def depResumenCrudo = sh(
          script: 'docker run --rm -v "$WORKSPACE:/app" -w /app "$IMAGEN_NODE" node scripts/jenkins/resumen-dependency-check.js 2>/dev/null || echo "0|no se pudo leer el reporte"',
          returnStdout: true
        ).trim()
        def depPartes = depResumenCrudo.tokenize('|')
        def depTotal = depPartes.size() > 0 ? depPartes[0] : '0'
        def depDetalle = depPartes.size() > 1 ? depPartes[1] : 'sin datos'
        def depNota = ''

        // Fecha legible, en horario de Chile.
        def sdf = new java.text.SimpleDateFormat("d 'de' MMMM 'de' yyyy, HH:mm", new Locale('es', 'CL'))
        sdf.setTimeZone(TimeZone.getTimeZone('America/Santiago'))
        def fecha = sdf.format(new Date())

        // A que control (de los 5) corresponde la etapa que fallo, si fallo
        // alguna. env.ETAPA_FALLIDA lo setea el post{failure{...}} de cada
        // stage (ver arriba). Si el pipeline nunca llega a fallar en una de
        // las 5, pero igual termina en FAILURE (ej. fallo el despliegue a
        // AWS, que corre despues de que las 5 ya pasaron), no hay que marcar
        // ningun control en rojo.
        def controles = controlesPipeline()
        def etapaFallida = env.ETAPA_FALLIDA ?: ''
        def idxFallo = -1
        for (int i = 0; i < controles.size(); i++) {
          if (controles[i].stage == etapaFallida) { idxFallo = i; break }
        }
        def falloEnDespliegue = !paso && etapaFallida == ETAPA_DESPLIEGUE
        def falloEnControl = !paso && idxFallo >= 0
        def falloDesconocido = !paso && !falloEnControl && !falloEnDespliegue

        def controlesConEstado = []
        for (int i = 0; i < controles.size(); i++) {
          def estado = 'ok'
          if (falloEnControl) {
            if (i < idxFallo) estado = 'ok'
            else if (i == idxFallo) estado = 'fail'
            else estado = 'pendiente'
          } else if (falloDesconocido) {
            estado = 'pendiente'
          }
          controlesConEstado.add(controles[i] + [estado: estado])
        }
        if (falloEnControl) {
          depNota = ' — no se evaluó: el pipeline se detuvo antes de llegar a esta etapa'
        }

        def colorTitulo = paso ? '#15724F' : '#AA3420'
        def badgeTexto = paso ? 'TODO OK' : 'PROBLEMA DETECTADO'
        def badgeColor = paso ? '#15724F' : '#AA3420'
        def badgeBg = paso ? '#E9F5EF' : '#FBEAE5'

        def resumenHtml
        if (paso) {
          resumenHtml = "Se revisó automáticamente el código de ${alcance} y pasó los 5 controles. No hace falta ninguna acción: este cambio está listo para que una persona del equipo lo revise y, si corresponde, lo apruebe en GitHub."
        } else if (falloEnControl) {
          resumenHtml = "Se revisó automáticamente el código de ${alcance} y el control <strong>\"${controles[idxFallo].nombre}\"</strong> no pasó. Por ahora este cambio no debería aprobarse ni mergearse: alguien del equipo técnico tiene que revisar el detalle (log completo más abajo) antes de seguir adelante."
        } else if (falloEnDespliegue) {
          resumenHtml = "Los 5 controles de seguridad de ${alcance} pasaron correctamente, pero el <strong>despliegue a AWS falló</strong> durante la etapa de prueba. Esto no es una falla de seguridad del código, sino un problema de infraestructura o del script de despliegue — conviene revisar el log completo igualmente."
        } else {
          resumenHtml = "El pipeline de ${alcance} no pudo completarse (se detuvo antes de llegar a las verificaciones de seguridad, por ejemplo al descargar el código). Revisar el log completo para más detalle."
        }

        def alcanceLabel = esPR ? "Pull Request #${env.CHANGE_ID}" : "rama ${env.BRANCH_NAME} (post-merge)"

        def cuerpo = franjaSuperiorHtml(badgeTexto, badgeColor, badgeBg)
        cuerpo += filaMetaHtml(alcance.capitalize(), fecha)
        cuerpo += bloqueResumenHtml(resumenHtml, colorTitulo, 'Resumen')
        cuerpo += checklistHtml(controlesConEstado)
        cuerpo += bloqueDependenciasHtml(depTotal, depDetalle, depNota)
        cuerpo += bloqueArchivosHtml(listaArchivosHtml)
        cuerpo += bloqueNormativoHtml()
        cuerpo += bloqueTecnicoHtml(alcanceLabel, currentBuild.currentResult, colorTitulo, env.GIT_COMMIT, env.BUILD_URL)
        cuerpo += pieBotonHtml('Ver log completo en Jenkins', "${env.BUILD_URL}console", paso ? '#111A2E' : '#AA3420')

        def preheader = paso
          ? 'Verificación de seguridad completada sin observaciones.'
          : 'La verificación de seguridad encontró un problema: revisar antes de aprobar.'

        def correoHtml = envoltorioHtml(cuerpo, preheader, "${env.BUILD_URL}console", env.GIT_COMMIT)

        emailext(
          to: 'carlos0tapi@gmail.com',
          subject: "[Carta Digital] ${paso ? '✅ Todo OK' : '⚠️ Hay un problema'} — ${esPR ? 'PR #' + env.CHANGE_ID : 'rama ' + env.BRANCH_NAME}",
          attachmentsPattern: 'reporte-dependencias/dependency-check-report.html',
          mimeType: 'text/html',
          body: correoHtml
        )
      }
    }
    success {
      echo 'Verificacion OK (el merge sigue necesitando al menos 1 aprobacion humana en GitHub).'
    }
    failure {
      echo 'Verificacion FALLIDA — revisar el log de la etapa que fallo. GitHub bloqueara el merge mientras este check este en rojo.'
    }
  }
}
