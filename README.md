# proyecto-marea

Marea: diario emocional con comunidad y grupos de apoyo, hecho en Flutter con Firebase.

El código de la app está en `flutter_proyecto__marea/`.

## Cómo correrlo

```
cd flutter_proyecto__marea
flutter pub get
flutter run
```

La app usa el proyecto de Firebase `proyecto-1-5a63c`. Para que te funcione el inicio de sesión con Google en Android, registra la huella SHA-1 de tu computadora en ese proyecto (`cd android` y luego `./gradlew signingReport`).

## Estructura de carpetas (`lib/`)

| Carpeta | Qué va ahí |
|---|---|
| `core/` | Colores, tema y tipografías |
| `models/` | Clases de datos (`AppUser`, `EmotionalRecord`, ...) |
| `services/` | Llamadas a Firebase y a APIs (funciones `Future`) |
| `providers/` | Estado de la app con Provider (`ThemeProvider`, `UserProvider`, ...) |
| `flows/<módulo>/screens/` | Pantallas de cada módulo |
| `widgets/` | Componentes reutilizables |

Las pantallas no llaman a Firebase directamente: usan un provider, y el provider usa un service.

## Notificaciones en la barra del celular

Cada notificación nueva que llega a `users/{uid}/notifications` (mensajes, grupos, foros...) aparece en la barra de notificaciones del celular, y el icono de la campana muestra un **punto rojo** mientras haya notificaciones sin leer (también en Ajustes → Notificaciones).

Cómo funciona:

- `NotificationsProvider.start()` escucha Firestore en tiempo real (se llama al entrar al diario; `stop()` al cerrar sesión).
- La primera lista que llega solo enciende el punto rojo. Lo que llegue **después**, sin leer, se manda a `LocalNotificationService` (`flutter_local_notifications`), que lo muestra en la barra. Cada notificación se avisa una sola vez.
- Al tocar el aviso se abre la pantalla de Notificaciones y se marca como leído (`core/app_navigator.dart`).
- Para que una parte de la app genere un aviso solo hay que seguir usando `NotificationService.create(...)`: no hay que tocar nada más.
- Android 13+ e iOS piden permiso la primera vez que se entra al diario. En pantalla bloqueada el contenido se oculta si el usuario lo tiene configurado así.

Límite importante: el aviso se muestra desde el propio celular, así que llega mientras la app está abierta o en segundo plano (Android la mantiene viva un rato). Si la app se cierra por completo o el sistema la detiene, no llega hasta que se vuelva a abrir. Para avisar con la app cerrada hace falta un servidor que mande el aviso por FCM (por ejemplo una Cloud Function que reaccione a `users/{uid}/notifications/{id}` y use el `fcmToken` del usuario); eso requiere el plan Blaze de Firebase. El canal `marea_notifications` y el icono ya están configurados para que esos avisos se vean igual.

Si agregan notificaciones a otra pantalla, el icono se pone con `NotificationBell()` (`widgets/notification_bell.dart`).

## Estructura de Firestore

Usen exactamente estos nombres de colecciones y campos.

```
users/{uid}
  nombre: string
  apellido: string
  email: string
  pais: string | null
  genero: string | null
  ocupacion: string | null   // opcional
  direccion: string | null   // opcional
  fcmToken: string          // token del dispositivo
  createdAt, updatedAt, tokenUpdatedAt: timestamp

users/{uid}/records/{yyyy-MM-dd}      // diario (CRUD), un registro por día; el id es la fecha
  date: timestamp
  mood: number (0 a 1)
  moodLabel: string
  note: string
  energy: string
  sleep: string
  thoughts: string
  createdAt, updatedAt: timestamp

users/{uid}/notifications/{id}
  title: string
  body: string
  type: string   // diario | foros | comentarios | logro | sistema (define el ícono)
  read: bool
  createdAt: timestamp

forums/{forumId}          // ids fijos: ansiedad-1, depresion-2, social-3...
  name, subtitle, category   // category: ansiedad | depresion | social
  introTitle, question, description   // textos de "Hablemos de..."
  isPublic: bool
  groupId: string            // grupo al que te une el foro
  order: number
  memberIds: [uid]           // quienes se unieron
  requestIds: [uid]          // solicitudes a foros privados
forums/{forumId}/topics/{topicId}
  title, text, authorId, authorName, votes, createdAt
forums/{forumId}/topics/{topicId}/comments/{commentId}
  text, authorId, authorName, createdAt

groups/{groupId}          // ids fijos: ansiedad, ansiedad-social, depresion
  name, topic, category, description, isPublic
  memberIds: [uid]           // "Mis grupos" = groups donde memberIds contiene tu uid
groups/{groupId}/members/{uid}                     // se crea al abrir el grupo
  name, lastSeen
groups/{groupId}/topics/{topicId}                  // zona de conversación
  title, text, authorId, authorName, createdAt
  commentCount: number, voterIds: [uid]
groups/{groupId}/topics/{topicId}/comments/{commentId}
  text, authorId, authorName, createdAt
groups/{groupId}/messages/{messageId}              // chat general del grupo
  text, authorId, authorName, createdAt
groups/{groupId}/directChats/{uidA_uidB}/messages/{messageId}   // chat entre dos (uids ordenados)
  text, authorId, authorName, createdAt
groups/{groupId}/resources/{resourceId}            // recursos útiles
  title, description, order
  body: string   // líneas "## Título", "- viñeta" o párrafo
groups/{groupId}/reviews/{uid}                     // reseñas del grupo
  rating: 1-5, updatedAt
```

Si un grupo no tiene temas o recursos, al abrirlo se crean los iniciales (`starterTopics` y `seedResources` en `lib/services/group_service.dart`).

Si la colección `forums` está vacía, al abrir Comunidad se crean los foros y grupos iniciales (`seedForums` y `seedGroups` en `lib/services/community_service.dart`).

La foto de perfil se guarda solo en el teléfono (no en Firestore): se copia a la carpeta de la app y su ruta se guarda con `shared_preferences` en la clave `profilePhoto_{uid}`.

Para crear una notificación desde cualquier parte de la app:

```dart
NotificationService.create(uid, title: 'Foros', body: 'Alguien comentó tu tema.', type: 'foros');
```

## Reglas de Firestore sugeridas

Pegarlas en la consola de Firebase, en Firestore Database → Reglas.

```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    // Cada usuario solo lee y escribe lo suyo.
    match /users/{uid}/{document=**} {
      allow read, write: if request.auth != null && request.auth.uid == uid;
    }
    match /users/{uid} {
      allow read, write: if request.auth != null && request.auth.uid == uid;
    }
    // Comunidad y grupos: cualquier usuario con sesión.
    match /forums/{document=**} {
      allow read, write: if request.auth != null;
    }
    match /groups/{document=**} {
      allow read, write: if request.auth != null;
    }
  }
}
```

## Cómo trabajamos

- Una rama por persona (`feature/...`) y pull request para unir a `main`.
- Si necesitas un paquete nuevo, avísale a Carlos antes de tocar `pubspec.yaml`.
- `git pull` seguido y commits pequeños.
