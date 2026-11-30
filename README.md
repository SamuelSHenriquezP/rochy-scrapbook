# Rochy

Cuaderno de recuerdos en Flutter con fotos, videos, notas de voz y ubicaciones
guardadas en el dispositivo.

## Mover y cambiar el tamaño

Mantén presionada una tarjeta para abrir su lista vertical de acciones. El menú
elige el lado con espacio y se mantiene dentro de la parte visible de la pantalla.
Para moverla, mantén presionado y arrastra; solo un dedo puede controlar el
lienzo a la vez.

En **Cambiar tamaño** puedes elegir diez combinaciones: medio ancho o ancho
completo, con cinco alturas. La selección se guarda al instante. También puedes
arrastrar los bordes blancos o la esquina inferior; tocar la esquina abre el
selector de tamaños.

## Mapa real

- Mapa interactivo de **OpenStreetMap** con `flutter_map`: calles, zoom y pines
  en latitud/longitud reales, con atribución visible.
- Ubicación del dispositivo mediante GPS y permiso solicitado al usarlo.
- Busca un lugar o pega coordenadas decimales, por ejemplo `10.4236,-75.5512`.
- Toca cualquier punto para colocar y guardar un pin. La consulta del nombre de
  la dirección conserva las coordenadas exactas que elegiste.
- El botón de direcciones abre **Google Maps** con ese destino exacto. Google
  Maps calcula la ruta desde la ubicación que tenga disponible. Si no se puede
  abrir, puedes copiar el enlace.
- Los recuerdos de ejemplo incluidos en el cuaderno son datos de demostración
  en Cartagena; no representan tu ubicación GPS.

Las búsquedas de nombres y el mapa requieren Internet. Sin conexión puedes
seleccionar coordenadas y conservarlas aunque no se encuentre la dirección.
La caché de teselas no garantiza un mapa completo sin conexión.

## Ejecutar y comprobar

Requiere Flutter con Dart 3.3 o posterior y el SDK de la plataforma elegida.

```sh
flutter pub get
flutter run
flutter analyze
flutter test
flutter build apk --release
```

El APK se genera en `build/app/outputs/flutter-apk/app-release.apk`. La
configuración actual firma las compilaciones de prueba con la clave de debug;
configura tu firma de distribución antes de publicar en una tienda.

## Servicios cartográficos

Datos de [OpenStreetMap](https://www.openstreetmap.org/copyright), bajo ODbL.
Se respeta la caché HTTP de `flutter_map` y no se precargan mapas masivamente.
Consulta la [política de teselas](https://operations.osmfoundation.org/policies/tiles/).

El geocodificador es [Photon](https://github.com/komoot/photon), software libre
basado en OpenStreetMap. La instancia pública de Komoot es un servicio de
demostración sin garantía de disponibilidad: para un despliegue de gran escala,
usa una instancia propia. Las búsquedas tienen demora y caché para reducir
peticiones. Los nombres o coordenadas consultados se envían a ese servicio;
los cuadernos se guardan localmente.

Se pueden configurar proveedores alternativos al compilar:

```sh
flutter run --dart-define=GEOCODER_URL=https://tu-instancia-photon.example
flutter run --dart-define=MAP_TILE_URL=https://tu-servidor.example/{z}/{x}/{y}.png
```

Los enlaces siguen el formato universal de [Google Maps URLs](https://developers.google.com/maps/documentation/urls/get-started), sin clave de API.

Las dependencias conservan sus respectivas licencias; usar OpenStreetMap no
otorga una licencia de código abierto a este proyecto.

## Sincronización de fotos y videos

En Android, sincronizar con conexión descarga automáticamente los archivos de
Firebase que aparecen en tus cuadernos. También se guarda cada archivo al abrirlo
por primera vez. Una vez descargados, las fotos y videos se abren desde el
almacenamiento privado de la app sin gastar datos. La primera descarga y los
enlaces a sitios externos necesitan conexión.

La galería de cuatro fotos permite ajustar la distribución, el orden, el zoom y
la posición de cada imagen en **Contenido**. Usa **Ver vista previa** para
comprobar el resultado antes de guardar. En **Diseño y tamaño** puedes cambiar
el ancho y la altura de la tarjeta en el cuaderno.

Con la sincronización automática activada, adjuntar o editar un recuerdo
programa su subida a Firebase Storage. Los fallos se reintentan mientras la app
está abierta y conectada. La nube recibe la referencia al archivo subido;
las rutas del teléfono se usan únicamente en el dispositivo.

Los archivos ausentes quedan pendientes, sin marcar el cuaderno como «al día».
Para recuperar archivos de versiones anteriores que nunca se subieron, abre la
app actualizada en el dispositivo que conserva los originales. La app intenta
encontrarlos en su carpeta multimedia y subirlos sin volver a adjuntarlos.

En web, IndexedDB conserva los archivos pendientes de subir para evitar el
límite de localStorage. Firebase Storage debe estar disponible para completar
la subida y para que otro dispositivo pueda mostrar el archivo.

## Privacidad y dispositivos

La descarga autenticada desde la web necesita la configuración CORS del bucket
además de las reglas de acceso. `storage.cors.json` conserva la configuración
para los dos dominios publicados de Rochy; Firebase Hosting no la despliega por
sí solo. En otro entorno se aplica al bucket con `gcloud storage buckets update
gs://rochy-172d1.firebasestorage.app --cors-file=storage.cors.json`.

Sam y Rochy tienen un código permanente diferente. Los códigos nuevos tienen
12 caracteres, se muestran en
tres grupos de cuatro y aceptan minúsculas, espacios o guiones al escribirlos.
Los códigos largos anteriores siguen siendo compatibles hasta cambiarlos desde
Configuración. El código permanente permite entrar desde un nuevo teléfono o
navegador y el dispositivo recuerda su perfil, sin correo
ni contraseña. Guarda tu código fuera del teléfono para poder recuperarlo.
En Configuración > Sincronización > Mi código de acceso y recuperación
puedes verlo, copiarlo o cambiarlo. Cambiarlo invalida el código anterior para
nuevos accesos; los dispositivos ya vinculados conservan su sesión.

Desactivar la sincronización no impide volver a abrir el cuaderno. Ante una
interrupción temporal de Firebase, el dispositivo vinculado conserva el acceso
local. Si la identidad caduca definitivamente, la app permite recuperar el
perfil con su código permanente sin borrar los cuadernos locales.

- Privado: solo los dispositivos del propietario leen y editan.
- Compartido: ambos perfiles leen y editan los módulos.
- Solo vista: la pareja lee y el propietario conserva la edición.

Firestore y Storage comprueban esos permisos en el servidor. El código de sala
identifica el espacio, pero no concede acceso. La app descarga los archivos con
la identidad del dispositivo. Firebase genera identificadores secretos de
descarga; la app no publica esos enlaces. Quien obtenga uno completo puede
abrir ese archivo. Los enlaces antiguos se revocaron durante la migración.
Esto no es cifrado de extremo a extremo.

Las eliminaciones se conservan al sincronizar y la exportación rápida para
compartir excluye cuadernos privados. Actualiza también la app del teléfono.
El GPS y los servicios externos necesitan permisos y conexión disponibles.
