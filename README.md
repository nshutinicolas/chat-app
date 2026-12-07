# Chat app

Chat App to implement message encryption that achieves End-to-End Encryption.

With this Project, I main to create a full E2EE with less third party libraries using websockets

## Backend

The backend architecture will be built with [Vapor](https://docs.vapor.codes/).

The repository is [Chat-backend](https://github.com/nshutinicolas/chat-app-backend)

## How to run the app

The minimum deployable version is iOS 17.6 and that means you need **Xcode 15+**

- Clone both this repo and the backend [repo](https://github.com/nshutinicolas/chat-app-backend)
- Open both projects in XCode and first run the server side
    - How to run a Vapor project
    ```swift
    swift run
    ```
    Make sure you have swift installed already
- In XCode, hit the run button with Mac are the runtime
- Run the App on any 2 different simulators to simulate the chat flow

### Project flow

| **Enter user name** | **Previous chat** |
| --- | --- |
| <img width="250" alt="Simulator Screenshot - iPhone 17 Pro - 2026-09-25 at 09 06 54" src="https://github.com/user-attachments/assets/cc31c6eb-ed35-4e29-9ae8-68aca7ed9d7d" /> | <img width="250" alt="Simulator Screenshot - iPhone 17 Pro - 2026-09-25 at 09 26 39" src="https://github.com/user-attachments/assets/e3968863-8474-4154-a68d-303b05c4a8a4" /> |

| **Start new chat** | **Chat messages** |
| --- | --- |
| <img width="250" alt="Simulator Screenshot - iPhone 17 Pro - 2026-09-25 at 09 37 35" src="https://github.com/user-attachments/assets/9c09d168-9e0e-4629-827e-5bc6639aa1c9" /> | <img width="250" alt="Simulator Screenshot - iPhone 17 Pro - 2026-09-25 at 09 26 44" src="https://github.com/user-attachments/assets/24c6b9d0-2324-475e-9bc4-c98c841a12c2" /> |

### Presentation

<video src="https://github.com/user-attachments/assets/3ef06369-3e71-4587-b635-d72243648eac" />
