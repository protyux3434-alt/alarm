# Despierta — versión AlarmKit (iOS 26)

Alarmas **del sistema** con tu canción: al sonar aparecen en la pantalla de
bloqueo con botones **Apagar** y **Posponer**, aunque el iPhone esté en
silencio, en modo Concentración o la app esté cerrada. Mientras está
pospuesta se ve la cuenta atrás en pantalla de bloqueo y Dynamic Island.

Mismo bundle que la app anterior (`com.arturo.despierta`), así que al
instalarla encima se conservan tus alarmas y canciones guardadas.

## Compilarla gratis con GitHub Actions (sin Mac)

1. En GitHub, crea un repositorio nuevo **público** (los minutos de macOS
   son gratis en repos públicos), por ejemplo `despierta-alarmkit`, sin
   README ni .gitignore.
2. En la página del repo vacío pulsa **«uploading an existing file»** y
   arrastra **todo el contenido de esta carpeta** (no la carpeta en sí):
   `Despierta.xcodeproj`, `Despierta`, `DespiertaWidget`, `Shared`,
   `.github`, `README.md` y `.gitignore`.
   - Si tu ordenador no te deja arrastrar la carpeta `.github` (empieza por
     punto), créala a mano: **Add file → Create new file**, escribe como
     nombre `.github/workflows/build-ipa.yml` y pega el contenido de ese
     archivo.
3. Pulsa **Commit changes**. Al subir a la rama `main`, el workflow
   **«Compilar Despierta (AlarmKit)»** arranca solo; si no, ve a la pestaña
   **Actions**, elige ese workflow y pulsa **Run workflow**.
4. Espera a que termine en verde (unos minutos). Entra en la ejecución y
   abajo, en **Artifacts**, descarga **Despierta-AlarmKit-IPA**. Dentro va
   `Despierta-AlarmKit.ipa`.
5. Instálala con **Sideloadly** con tu Apple ID, **encima de la anterior,
   sin borrar la app**. Con Apple ID gratuito hay que refrescarla cada
   7 días reinstalando encima (la extensión de widget cuenta como una app
   más de las 3 que deja el Apple ID gratuito).
6. Al abrirla acepta el permiso de **alarmas del sistema**. Toca
   **«Probar en 10 s»**, bloquea el iPhone y comprueba que salta la alarma
   con Apagar/Posponer.

Si el workflow falla, abre el paso en rojo, copia el error y pásamelo: se
corrige y se vuelve a subir.

## Compilarla en un Mac

Abre `Despierta.xcodeproj` con Xcode 26, elige tu equipo en Signing &
Capabilities de los dos targets (app y widget) y ejecuta en tu iPhone.

## Cómo funciona

- Cada alarma activa se programa en AlarmKit con repetición semanal o una
  sola vez; **Posponer** usa la cuenta atrás del sistema (`postAlert`).
- El sonido es un recorte de 29 s de tu canción (desde el segundo que
  elijas) guardado en `Library/Sounds`; el sistema lo repite en bucle
  hasta apagar o posponer.
- Buscar canción en internet (Apple/Deezer, trozo oficial de 30 s) o
  importar tu MP3 desde Archivos, como en la versión anterior.
- Sin secretos ni datos personales en el código: se puede subir tal cual a
  un repo público.

Requiere iOS 26 o superior.

<!-- relanzar compilación 2026-12-14 -->
