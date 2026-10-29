# Beam Scan – Ayuda

Beam Scan escanea tarjetas de identidad, pasaportes, fotos antiguas y documentos de varias páginas con un escáner AirScan (eSCL) conectado a la red. Detecta y endereza las tarjetas automáticamente, y las guarda o imprime a tamaño real en un PDF A4. Todo se procesa en tu Mac; no se envían datos al exterior.

## Primeros pasos

- El Mac y el escáner deben estar en la misma red. La mayoría de los modelos de red de Canon, Epson, Brother, HP, Xerox, Kyocera, Ricoh y Lexmark admiten AirScan.
- Al abrir la app por primera vez, macOS solicita acceso a la **Red local**. Selecciona **Permitir**. Puedes activar el permiso más tarde en Ajustes del Sistema › Privacidad y seguridad › Red local.
- El escáner se detecta automáticamente y su nombre y estado aparecen arriba a la izquierda. Si no se encuentra, usa **Por dirección IP…** en Ajustes › Escáner › Dispositivo. Si no indicas un puerto, se prueban los habituales (80, 443, 8080). Para una conexión cifrada, añade `https://` al principio de la dirección.

### En el iPhone

- Permite el acceso a la **Red local** cuando se solicite. Puedes activarlo más tarde en Ajustes › Privacidad y seguridad › Red local.
- **Ajustes** y **Ayuda de Beam Scan** están en el menú **Más** de la parte superior derecha, junto con **Compartir…**. El idioma de la app se elige en la app Ajustes, en la página de Beam Scan.
- Cambia el tipo con las pestañas de arriba o deslizando por el centro de la pantalla. Los atajos de teclado de esta ayuda son para el Mac.
- El reconocimiento y la creación de PDF se realizan en el iPhone. Si sales de la app durante un escaneo, el escaneo se cancela; vuelve a escanear al regresar.

### Escáner de demostración

¿No tienes un escáner a mano? Elige **Escáner de demostración** como dispositivo en el panel del escáner. Devuelve tarjetas de ejemplo incluidas en la app, así puedes probar cada paso sin hardware. Si tras unos diez segundos no se ha encontrado ningún escáner, aparece **Probar el escáner de demostración** en el panel del escáner y en la pantalla vacía.

## Modos de escaneo

Elige un modo en la barra superior o en el menú **Escaneo**.

### Simple (⌘1)

Escanea las tarjetas una a una, con instrucciones paso a paso.

1. Coloca la tarjeta sobre el cristal, a 3–5 mm de los bordes.
2. Pulsa **Escanear la siguiente** (⌘T). Primero se obtiene una vista previa rápida para localizar la tarjeta; después se escanea solo su área a la resolución elegida.
3. Si tiene reverso, dale la vuelta y pulsa ⌘T de nuevo.
4. Añade la siguiente tarjeta con **Nueva tarjeta** (⌘N).

Si se detectan varias tarjetas sobre el cristal, la app propone el modo **Múltiple**.

### Múltiple (⌘2)

Escanea varias tarjetas en una sola pasada.

1. Coloca las tarjetas sobre el cristal, dejando al menos 1 cm entre ellas, y pulsa **Escanear anversos**.
2. Da la vuelta a las tarjetas con reverso sin cambiar su posición y pulsa **Escanear reversos**. Los reversos se emparejan con los anversos según su posición sobre el cristal.
3. Elige cómo guardar: **Un solo PDF** (todas las tarjetas en páginas A4) o **Páginas separadas** (un archivo por tarjeta). Puedes cambiarlo más tarde con **¿Cómo guardar?**.

### Fotos (⌘3)

Para archivar fotos antiguas a la máxima resolución (1200 ppp en este escáner).

1. Coloca una o varias fotos sobre el cristal, dejando espacio entre ellas.
2. Pulsa **Escanear fotos**. Cada foto se detecta en la vista previa y se escanea por separado, en color y en modo foto.
3. Las fotos se enderezan y recortan automáticamente. Si hace falta, puedes girarlas 90° o quitarlas de la lista.
4. Elige una carpeta con **Guardar fotos…**. Cada foto se guarda a resolución completa como JPEG (calidad del 95 %) o TIFF, con el nombre `Photo_fecha_n`. No se sobrescriben los archivos existentes en la carpeta.

Si no se encuentra ninguna foto, se escanea todo el cristal a 600 ppp. Los escaneos de alta resolución pueden tardar varios minutos.

### Documentos (⌘4)

Escanea documentos A4 de varias páginas con escáneres que tengan alimentador automático de documentos (ADF).

1. Coloca el papel en el alimentador con la cara que quieras escanear hacia arriba y pulsa **Escanear documentos**.
2. Puedes reordenar, girar o eliminar páginas. **Añadir páginas** inicia otra pasada del alimentador; **Escanear página en el cristal** añade una página desde el cristal.
3. **Guardar PDF** reúne todas las páginas a tamaño real en un solo PDF.

La app avisa si el alimentador está vacío, hay un atasco de papel o la tapa está abierta. No pases las tarjetas de identidad por el alimentador; escanéalas sobre el cristal.

## Tarjetas y recorte

- Las tarjetas se enderezan automáticamente aunque estén algo inclinadas sobre el cristal. Si están boca abajo respecto a la orientación del texto, se giran según este.
- La lista de la izquierda muestra el nombre, el tipo de documento y las caras escaneadas de cada tarjeta. Haz clic con el botón derecho en una tarjeta para cambiar su tipo o quitarla.
- Usa ⌘+ / ⌘− para ampliar o reducir, y ⌘0 para ajustar la imagen o verla a tamaño real.
- Para recortar manualmente, mantén pulsada ⌥ y arrastra sobre la tarjeta. También puedes ajustar el área con el teclado y VoiceOver. Return aplica el recorte; Escape lo cancela. El área recortada manualmente se considera la tarjeta y su tamaño de impresión se calcula a partir de ella.
- **Girar** permite girar cada cara por separado 90°.
- Pellizca o desplázate con ⌘ pulsada para cambiar el zoom; haz doble clic para ampliar.

## Reconocimiento de documentos (Apple Intelligence)

La app identifica cada tarjeta en tu Mac; no envía nada al exterior.

- Lee las zonas de lectura mecánica (MRZ) de pasaportes, tarjetas de identidad y permisos de residencia. Admite los formatos TD1, TD2 y TD3 y números de documento largos. Verifica los dígitos de control.
- Si no hay MRZ (por ejemplo, en un permiso de conducir), el modelo de lenguaje del dispositivo estima el tipo de documento y el país cuando Apple Intelligence está activado.
- El tipo de documento aparece junto a cada tarjeta y, al guardar, se propone un nombre como **Personalausweis_DE_2026-10-09**. Puedes cambiarlo en el cuadro de diálogo de guardado.
- En el escaneo múltiple, aparece un aviso si un reverso se identifica como un tipo de documento distinto del anverso.
- El texto reconocido no se guarda. Solo se mantienen en memoria el tipo de documento y el país mientras la app está abierta.

## Apple Intelligence

En Ajustes › **Inteligencia**, la línea de disponibilidad indica si Apple Intelligence está listo, desactivado en Ajustes del Sistema, no disponible en este Mac o si su modelo sigue descargándose. Si está desactivado, **Abrir Ajustes del Sistema** abre los ajustes del sistema.

- **Reconocer documentos:** Identifica tipos de documento y comprueba las caras emparejadas mediante OCR y reglas en el dispositivo. Al desactivarlo también se detienen el modelo, las sugerencias de nombres, las plantillas automáticas y los avisos de caducidad.
- **Usar Apple Intelligence:** Primero comprueba las reglas de MRZ y títulos de documentos; solo si no identifican el tipo utiliza el modelo en el dispositivo, con un límite de 4 segundos. Este interruptor queda deshabilitado cuando el reconocimiento está desactivado.
- **Sugerir nombres de archivo:** Sugiere nombres a partir del tipo reconocido mediante reglas en el dispositivo.
- **Seleccionar plantillas automáticamente:** Aplica una plantilla adecuada mediante reglas en el dispositivo hasta que elijas una por tu cuenta.
- **Avisar sobre documentos caducados:** Comprueba la fecha de caducidad de la MRZ mediante reglas en el dispositivo y avisa si el documento ha caducado.

Los cinco interruptores están activados por defecto. Todo permanece en este Mac; el texto reconocido nunca se guarda.

## Ajustes de página y guardado

El panel derecho (⌥⌘I) muestra la vista previa A4 y los ajustes de salida.

- **Disposición:** Automático (según tamaño), Una debajo de otra (dos columnas) o Una al lado de otra (reverso a la derecha). La disposición apilada permite colocar cuatro tarjetas con anverso y reverso en una página A4.
- **Tamaño:** Tamaño real (escaneado) o Tarjeta de identidad (85,6 mm). La segunda opción imprime siempre la tarjeta con sus dimensiones oficiales.
- **Tarjetas sobrantes:** Continuar en la página siguiente o Reducir (una sola página).
- **Archivo:** Límite de tamaño del PDF: 1, 2 o 5 MB, o Sin límite (máxima calidad). Útil para correos electrónicos o formularios web.
- **Guardar como PDF…** (⌘S) e **Imprimir…** (⌘P) usan siempre una escala del 100 %. La tarjeta impresa debe medir 85,6 mm de largo.

## Ajustes (⌘,)

- **General:** Idioma de la app (turco, inglés, alemán, francés, español, italiano, neerlandés, polaco). El cambio se aplica al reiniciar.
- **Escáner:**
  - Selección del dispositivo y dirección IP.
  - Resolución y color.
  - **Modo de escaneo:** Automático, Foto o Texto y gráficos. El modo foto conserva el retrato y los colores lo más fielmente posible.
  - **Brillo** y **Contraste**, si el escáner los admite, y un botón para restablecerlos.
- **Salida:** Los ajustes de página y archivo descritos arriba.
- **Plantillas:** Tipos de documento predefinidos (Personalausweis, Reisepass, Führerschein, Aufenthaltstitel, Gesundheitskarte, Schwerbehindertenausweis) y tus propias plantillas. La plantilla determina si el documento tiene reverso. Se pide confirmación antes de eliminar tus plantillas.

## Estado del escáner

La barra superior muestra el estado del escáner: Listo, Ocupado, Inaccesible o Problema. Haz clic en el estado para ver los detalles.

- Niveles de tinta o tóner.
- Estado de reposo. El escáner sale del reposo al iniciar un escaneo.
- Situaciones que requieren atención: poca tinta, cartucho ausente, falta de papel o atasco, tapa del alimentador abierta y similares.
- Ajustes de energía de las impresoras HP. La app indica si la impresora se apaga tras un tiempo de inactividad. Configura Auto-Off como **Never** en la página de ajustes de la impresora para mantener el escáner accesible.
- El botón **Abrir página web** abre la página de ajustes del escáner.

Si el escáner guardado está en reposo o apagado, permanece en la lista como **Escáner guardado (sin conexión)**. La app se reconecta automáticamente cuando se enciende. Si vuelve a estar listo tras al menos 30 segundos sin conexión, la app avisa en la línea de estado y, si está en segundo plano, mediante una notificación de macOS.

## Atajos de teclado

| Atajo | Acción |
|---|---|
| ⌘T | Iniciar el siguiente escaneo |
| ⌘. | Cancelar el escaneo |
| ⌘N | Nueva tarjeta |
| ⌘S | Guardar como PDF |
| ⌘P | Imprimir |
| ⌘1 / ⌘2 / ⌘3 / ⌘4 | Simple / Múltiple / Fotos / Documentos |
| ⌥⌘I | Mostrar/ocultar el panel de vista previa |
| ⌘+ / ⌘− / ⌘0 | Ampliar / Reducir / Ajustar |
| ⌘, | Ajustes |

## Privacidad y seguridad

- El escaneo, el reconocimiento y la creación de PDF se realizan íntegramente en tu Mac. La app no envía datos a internet.
- Los archivos temporales se guardan en una carpeta exclusiva de la app y se eliminan automáticamente.
- Antes de usar la dirección del escáner guardado, se verifica la identidad del dispositivo (UUID y modelo). Otro dispositivo de la red no puede ocupar su lugar.
- En los escáneres con conexión cifrada (HTTPS), el certificado se guarda en la primera conexión. Si cambia después, se rechaza la conexión.

## Solución de problemas

- **"Inaccesible":** El escáner puede estar apagado o en reposo (pulsa el botón de encendido), o puede haberse perdido la conexión Wi-Fi. Comprueba que el acceso a la red local esté permitido.
- **No se encuentra la tarjeta:** Colócala a 3–5 mm de los bordes y cierra la tapa. Los bordes oscuros en la vista previa indican que la tapa está abierta.
- **La tarjeta toca el borde del cristal:** Muévela un poco hacia dentro y vuelve a escanear; de lo contrario, el borde puede quedar cortado.
- **Tamaño incorrecto al imprimir:** En el cuadro de diálogo de impresión, comprueba que la escala sea del 100 % y que «Ajustar a la página» esté desactivado.
- **El escaneo tarda mucho:** Las fotos y los escaneos de alta resolución pueden tardar minutos. Si el escaneo no avanza, la app lo detiene al cabo de un tiempo; también puedes cancelarlo con ⌘..
- **No llegan notificaciones:** Permite las notificaciones en Ajustes del Sistema › Notificaciones › Beam Scan.
