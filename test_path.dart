import 'dart:io';
import 'package:path_provider/path_provider.dart';

void main() async {
  // Get the documents directory (same as your app uses)
  final docsDir = await getApplicationDocumentsDirectory();
  final modelDir = Directory('${docsDir.path}/moonshine-merge-onnx');

  print('=== Model Directory Path ===');
  print('Documents Directory: ${docsDir.path}');
  print('Model Directory: ${modelDir.path}');
  print('');
  print('Expected structure:');
  print('${modelDir.path}/');
  print('├── onnx/');
  print('│   ├── encoder_model.onnx');
  print('│   └── decoder_model_merged.onnx');
  print('└── tokenizer.json');
  print('');
  print('This is the path that will be passed to Rust!');
}
