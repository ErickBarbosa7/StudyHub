# StudyHub

Este repositorio contiene el código fuente de una aplicación de salas colaborativas en tiempo real. Está estructurado como un monorepo que incluye tanto el cliente web como el servidor de comunicaciones.

## Cómo trabajamos

El proyecto usa ramas: `main` es producción, `dev` es la integración y cada tema va en su propia rama corta, siempre mediante pull request. La guía completa (tipos de rama, ciclo de trabajo, checks obligatorios y qué hacer cuando algo sale mal) está en **[`context/ramas.md`](context/ramas.md)**.

## Metodología

Toda feature se diseña primero como spec en [`specs/`](specs/) (ver [`CLAUDE.md`](CLAUDE.md)).

## Cuentas, salas y Spotify

- **Sin registro:** al abrir la app, el servidor crea una identidad de invitado (token JWT). Se puede crear y unirse a salas sin cuenta.
- **Cuenta opcional** (email + contraseña): guarda las salas, muestra "Mis salas" y permite entrar desde cualquier dispositivo. Al registrarse, el invitado se convierte en cuenta sin perder nada. Spec: [`specs/001-cuentas-opcionales-y-salas-persistentes.md`](specs/001-cuentas-opcionales-y-salas-persistentes.md).
- **Salas:** las de invitado son temporales (se borran tras 7 días sin actividad); las de cuenta son persistentes, máximo 10 por cuenta.
- **Spotify:** conectar la cuenta desde la sala para ver y controlar lo que suena (web). Spec: [`specs/002-integracion-spotify.md`](specs/002-integracion-spotify.md).

Variables de entorno del backend (`B_StudyHub/.env`):

| Variable | Uso |
|----------|-----|
| `PORT` | Puerto HTTP (por defecto 4000) |
| `MONGODB_URI` | Conexión a MongoDB |
| `CORS_ORIGIN` | Origen permitido para Socket.io |
| `JWT_SECRET` | **Obligatoria**, mínimo 32 caracteres (`openssl rand -hex 32`). Sin ella el servidor no arranca |

Para probar Spotify en local hay que abrir la app en `http://127.0.0.1:5000` (Spotify no acepta `localhost` como redirect URI) y estar añadido en *User Management* del dashboard de Spotify.

## Arquitectura del Proyecto

El proyecto está dividido en dos directorios principales:

* `frontend/`: Aplicación cliente desarrollada en Flutter con soporte para compilación web.
* `backend/`: Servidor encargado de gestionar las conexiones en tiempo real mediante WebSockets.

## Requisitos previos

Para ejecutar este proyecto en un entorno local, necesitas tener instalado:

* Flutter SDK (versión estable más reciente)
* Entorno de ejecución para el backend (ej. Node.js o el lenguaje que estés utilizando)
* Git

## Configuración y ejecución local

### 1. Levantar el Backend (WebSockets)

Abre una terminal y navega al directorio del backend:

```bash
cd backend
# Instala las dependencias necesarias
npm install 
# Inicia el servidor local (usualmente en el puerto 3000 u 8080)
npm start
