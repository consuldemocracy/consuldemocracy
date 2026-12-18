# Sugerencias de Propuestas con IA

## Resumen

La funcionalidad de Sugerencias de Propuestas con IA permite a los usuarios obtener sugerencias sobre una propuesta antes de enviarla. Al crear o editar una propuesta, los usuarios pueden hacer clic en un botón para que un Modelo de Lenguaje Grande (LLM) evalúe el título, el resumen y el texto de su borrador según una lista de criterios definida por los administradores.

Para cada criterio, las sugerencias indican si se cumple, se cumple parcialmente o no se cumple, y qué se podría mejorar. El LLM nunca reescribe la propuesta; los usuarios deciden qué cambiar.

## Configuración

### Paso 1: Configurar el LLM

Configura un proveedor y un modelo de LLM como se describe en la documentación de [Traducciones de contenido de usuario](user_content_translations.md).

### Paso 2: Activar la funcionalidad

1. Ve a **Administración > Configuración global > Configuración LLM**
2. Activa la funcionalidad **Sugerencias de Propuestas con IA**
3. Opcionalmente, edita los **Criterios de Sugerencias de Propuestas**

La funcionalidad solo se puede activar cuando hay un proveedor y un modelo de LLM seleccionados.

### Paso 3: Definir los criterios (opcional)

Los criterios son una lista de texto donde cada línea contiene un título corto, dos puntos y una explicación. Por ejemplo:

```text
- El título es breve y descriptivo: se entiende sin leer el resto de la propuesta.
- Nada está escrito en mayúsculas: ni el título ni frases enteras.
```

El LLM evalúa los criterios en el orden indicado, y las sugerencias se escriben en el idioma en el que el usuario navega por la web.

### Paso 4: Personalizar el prompt (opcional)

El prompt está definido como `proposal_feedback_prompt` en `config/llm_prompts.yml`. Utiliza los marcadores `%{criteria}`, `%{proposal}` y `%{output_locale}`.

Las partes del prompt que no cambian van primero y la propuesta va al final, para que los proveedores que admiten caché de prompts puedan reutilizar el principio del prompt entre peticiones. Mantén este orden al personalizarlo.

## Cómo funciona

1. El usuario rellena el título, el resumen y/o el texto de la propuesta y hace clic en **Obtener sugerencias**
2. Los datos del formulario se envían a `ProposalFeedbackController#create`, que extrae la traducción que se está editando, o la primera con contenido
3. `ProposalFeedback::Llm::Client` envía los campos y los criterios al LLM
4. Las sugerencias se muestran como una lista debajo de los campos del formulario; los enlaces, imágenes y HTML de la respuesta del LLM se ignoran
5. El usuario puede editar la propuesta y hacer clic en **Actualizar sugerencias** para evaluarla de nuevo

Las sugerencias no se guardan; no se envía nada al LLM hasta que el usuario hace clic en el botón.

La funcionalidad no está disponible en la sección de gestión, ya que los gestores crean propuestas en nombre de otros usuarios.

## Límite de peticiones

Para evitar abusos y costes inesperados, cada usuario puede pedir sugerencias 10 veces cada 15 minutos, y cada campo enviado al LLM se limita a 6.000 caracteres.

## Consideraciones de precio

Cada petición envía el prompt, los criterios y los campos de la propuesta, y recibe una frase corta por criterio. Con los criterios por defecto, una petición típica usa entre 500 y 1.500 tokens de entrada y entre 100 y 300 tokens de salida.
