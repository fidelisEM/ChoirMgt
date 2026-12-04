import 'dart:async';
import 'dart:html' as html;
import 'dart:typed_data';
import '../../utils/logger.dart';

class ProfileImagePicker {
  static Future<Uint8List?> pickImage() async {
    try {
      final uploadInput = html.FileUploadInputElement()
        ..multiple = false
        ..accept = 'image/*';
      final completer = Completer<Uint8List?>();
      Logger.debug('FileUploadInputElement created');

      uploadInput.onChange.listen((_) async {
        Logger.debug('File input onChange triggered');
        final files = uploadInput.files;
        Logger.debug('Files selected: ${files?.length ?? 0}');
        if (files?.isEmpty ?? true) {
          if (!completer.isCompleted) completer.complete(null);
          return;
        }

        final file = files!.first;
        Logger.debug('File selected: ${file.name}, size: ${file.size}');
        final reader = html.FileReader();
        reader.readAsArrayBuffer(file);
        await reader.onLoadEnd.first;
        if (reader.error != null) {
          Logger.error('Unable to read selected image: ${reader.error}');
          if (!completer.isCompleted) completer.complete(null);
          return;
        }

        final result = reader.result;
        if (result is ByteBuffer) {
          if (!completer.isCompleted) {
            completer.complete(Uint8List.view(result));
          }
        } else if (result is Uint8List) {
          if (!completer.isCompleted) completer.complete(result);
        } else {
          Logger.error('Image picker returned an unexpected file format');
          if (!completer.isCompleted) completer.complete(null);
        }
      });

      uploadInput.click();
      Logger.debug('File input clicked');

      return completer.future;
    } catch (e) {
      Logger.error('Error picking image on web', e);
      return null;
    }
  }
}
