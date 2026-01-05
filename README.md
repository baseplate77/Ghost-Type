# SwiftType (Local Voice Dictation)

SwiftType is a privacy-focused, local voice dictation application for macOS. It allows you to transcribe speech to text in real-time without sending any audio data to the cloud.

It features a native macOS floating panel for seamless integration with your workflow, allowing you to quickly dictate text and copy it to other applications.

## 🏗️ Architecture

This project uses a hybrid architecture to combine the UI capabilities of Flutter with the performance and system integration of Rust and Swift.

*   **Frontend (UI)**: Built with **Flutter**. It handles the application lifecycle, system tray management, and some UI logic.
*   **Native Integration**: **Swift** is used to create the floating "Spotlight-like" panel (`NSPanel`). It handles audio recording (`AVAudioRecorder`), global hotkeys, and the "always-on-top" window behavior.
*   **Backend (Inference)**: **Rust** drives the machine learning inference. It uses `ort` (ONNX Runtime) to run the **Parakeet TDT** speech-to-text model highly efficiently on the CPU/GPU.
*   **Communication**:
    *   **Dart ↔ Rust**: `flutter_rust_bridge` is used for type-safe, high-performance FFI (Foreign Function Interface).
    *   **Dart ↔ Swift**: Flutter `MethodChannel` is used to coordinate the floating panel state and pass transcription paths.

## 🚀 Purpose

The goal of SwiftType is to provide a "Superwhisper-like" experience that is:
1.  **Private**: No data leaves your machine.
2.  **Fast**: Optimized local inference using quantized ONNX models.
3.  **Convenient**: Global hotkey access (`Ctrl+Space`) and system integration.

## 🛠️ Installation

### Prerequisites
*   **Flutter SDK**: [Install Flutter](https://docs.flutter.dev/get-started/install/macos)
*   **Rust**: [Install Rust](https://www.rust-lang.org/tools/install)
*   **Xcode**: Required for macOS development.

### 1. Clone the Repository
```bash
git clone https://github.com/yourusername/swifttype.git
cd swifttype
```

### 2. Download Model Files
This application requires the **Parakeet TDT 0.6b** model in ONNX format. Due to their size, these files are not included in the repository.

1.  Create the directory:
    ```bash
    mkdir -p assets/parakeet-tdt-0.6b-v2
    ```
2.  Download the following ONNX files and place them inside `assets/parakeet-tdt-0.6b-v2/`:
    *   `encoder.int8.onnx`
    *   `decoder.int8.onnx`
    *   `joint.enc.int8.onnx`
    *   `joint.joint_net.int8.onnx`
    *   `joint.pred.int8.onnx`
    *   `nemo128.onnx`
    *   `tokens.txt`

    *(Note: If you are using your own exported models, ensure the filenames match exactly as the application expects them.)*

### 3. Build and Run
Generate the Rust bindings and run the app:
```bash
flutter_rust_bridge_codegen generate
flutter run -d macos
```

## 🎮 How to Use

1.  **Launch**: Start the application. You will see a new icon in your system tray (menu bar).
2.  **Activate**: Press **`Ctrl + Space`** to toggle the dictation panel.
3.  **Dictate**: The panel opens in "Recording" mode. Speak your text.
4.  **Stop**:
    *   Click the **Stop** button.
    *   Or press the hotkey again to stop and transcribe.
5.  **Transcribe**: The app will process the audio locally.
6.  **Use**:
    *   The transcribed text will appear in the panel.
    *   Press **`Cmd + C`** (or click Copy) to copy the text to your clipboard.
    *   The panel will close automatically after copying.
7.  **Auto-Replace**: You can configure text replacements (macros) that are applied automatically to your transcriptions.

## 📦 Dependencies
*   `flutter_rust_bridge`: Bridging Dart and Rust.
*   `ort`: Rust bindings for ONNX Runtime.
*   `hotkey_manager`: For global keyboard shortcuts.
*   `tray_manager`: For the system tray icon and menu.

## 📄 License
[MIT License](LICENSE)
