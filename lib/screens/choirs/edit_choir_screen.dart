import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../models/choir_model.dart';
import '../../services/choir_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/app_translations.dart';
import '../../utils/choir_codes.dart';
import '../../utils/helpers.dart';
import '../../utils/logger.dart';
import '../../widgets/choir_location_fields.dart';
import '../../widgets/page_column.dart';

class EditChoirScreen extends StatefulWidget {
  const EditChoirScreen({super.key, required this.choir});
  final ChoirModel choir;

  @override
  State<EditChoirScreen> createState() => _EditChoirScreenState();
}

class _EditChoirScreenState extends State<EditChoirScreen> {
  final _formKey = GlobalKey<FormBuilderState>();
  final ImagePicker _picker = ImagePicker();
  final ChoirService _choirService = ChoirService();
  File? _selectedImage;
  Uint8List? _webImageBytes;
  String? _currentImageUrl;

  // Where the choir is: the same pickers as when it was registered.
  ChoirLocation _location = const ChoirLocation();
  final _decaniaController = TextEditingController();

  // Add controllers for core fields
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _acronymController = TextEditingController();
  late ChoirModel _choir = widget.choir;
  bool _settingAcronym = false;
  final TextEditingController _descriptionController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _currentImageUrl = widget.choir.imageUrl;
    _initializeFormData();
  }

  void _initializeFormData() {
    _location = ChoirLocation(
      country: widget.choir.country ?? '',
      diocese: widget.choir.diocese ?? '',
      parish: widget.choir.parish ?? '',
    );

    _decaniaController.text = widget.choir.decania ?? '';

    // Initialize core field controllers
    _nameController.text = widget.choir.name;
    _descriptionController.text = widget.choir.description;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('choirEditAction')),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 2,
      ),
      body: PageColumn(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Consumer2<ChoirController, AuthController>(
            builder: (context, choirController, authController, child) {
              return FormBuilder(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildImagePicker(),
                    const SizedBox(height: 20),
                    _buildNameField(),
                    const SizedBox(height: 16),
                    _buildChoirCode(),
                    const SizedBox(height: 16),
                    _buildDescriptionField(),
                    const SizedBox(height: 16),
                    _buildLocationFields(),
                    const SizedBox(height: 20),
                    _buildActionButtons(choirController),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  /// The choir's code (KTB-001), fixed once issued. A choir that has no
  /// acronym yet can be given one here, once.
  Widget _buildChoirCode() {
    final code = _choir.code;
    if (code != null) {
      return InputDecorator(
        decoration: InputDecoration(
          labelText: context.tr('choirCodeLabel'),
          prefixIcon: const Icon(Icons.badge_outlined),
          helperText: context.tr('choirAcronymHelp'),
          helperMaxLines: 3,
        ),
        child: Text(
          code,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('choirSetAcronymTitle'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            context.tr('choirSetAcronymBody'),
            style: const TextStyle(fontSize: 13, color: AppColors.gray600),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _acronymController,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [
                    TextInputFormatter.withFunction(
                      (old, value) => value.copyWith(
                        text: normaliseAcronym(value.text),
                        selection: TextSelection.collapsed(
                          offset: normaliseAcronym(value.text).length,
                        ),
                      ),
                    ),
                  ],
                  decoration: InputDecoration(
                    labelText: context.tr('choirAcronymLabel'),
                    hintText: 'KTB',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: _settingAcronym ? null : _claimAcronym,
                child: _settingAcronym
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(context.tr('choirSetAcronymAction')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _claimAcronym() async {
    final acronym = normaliseAcronym(_acronymController.text);
    if (!isValidAcronym(acronym)) {
      Helpers.showErrorSnackbar(context.tr('choirAcronymInvalid'));
      return;
    }
    final user = context.read<AuthController>().currentUser;
    final choirs = context.read<ChoirController>();
    setState(() => _settingAcronym = true);
    final updated = await ChoirService().setAcronym(_choir.id, acronym);
    if (!mounted) return;
    setState(() => _settingAcronym = false);
    if (updated == null || updated.code == null) {
      Helpers.showErrorSnackbar(context.tr('choirAcronymFailed'));
      return;
    }
    setState(() {
      _choir = _choir.copyWith(
        acronym: updated.acronym,
        choirNumber: updated.choirNumber,
      );
    });
    if (user != null) {
      choirs.loadChoirs(userId: user.id, adminView: user.isAdmin);
    }
    Helpers.showSuccessSnackbar(
      '${context.tr('choirAcronymSet')} ${updated.code}',
    );
  }

  Widget _buildImagePicker() {
    return Column(
      children: [
        Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(
            color: Colors.grey[200],
            borderRadius: BorderRadius.circular(60),
            border: Border.all(color: AppColors.primary, width: 2),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(58),
            child: _getImageWidget(),
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton.icon(
          onPressed: _pickImage,
          icon: const Icon(Icons.camera_alt),
          label: Text(context.tr('choirChangeImageLabel')),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.secondary,
            foregroundColor: Colors.white,
          ),
        ),
      ],
    );
  }

  Widget _getImageWidget() {
    if (_webImageBytes != null) {
      return Image.memory(_webImageBytes!, fit: BoxFit.cover);
    } else if (_selectedImage != null) {
      return Image.file(_selectedImage!, fit: BoxFit.cover);
    } else if (_currentImageUrl != null && _currentImageUrl!.isNotEmpty) {
      return Image.network(
        _currentImageUrl!,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return const Icon(Icons.music_note, size: 50, color: Colors.grey);
        },
      );
    } else {
      return const Icon(Icons.music_note, size: 50, color: Colors.grey);
    }
  }

  Widget _buildNameField() {
    return TextFormField(
      controller: _nameController,
      decoration: InputDecoration(
        labelText: context.tr('choirNameLabel'),
        border: const OutlineInputBorder(),
        prefixIcon: const Icon(Icons.music_note),
      ),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return context.tr('choirNameRequiredError');
        }
        return null;
      },
    );
  }

  Widget _buildDescriptionField() {
    return TextFormField(
      controller: _descriptionController,
      decoration: InputDecoration(
        labelText: context.tr('description'),
        border: const OutlineInputBorder(),
        prefixIcon: const Icon(Icons.description),
      ),
      maxLines: 3,
      maxLength: 500,
      validator: (value) {
        if (value != null && value.length > 500) {
          return context.tr('choirDescriptionTooLongError');
        }
        return null;
      },
    );
  }

  Widget _buildLocationFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ChoirLocationFields(
          initial: _location,
          onChanged: (location) => _location = location,
        ),
        const SizedBox(height: 16),
        // Where the choir's parish sits; used to group choirs for the
        // Decania Treasurer.
        TextField(
          controller: _decaniaController,
          decoration: InputDecoration(
            labelText: context.tr('choirDecaniaLabel'),
            helperText: context.tr('choirDecaniaHelp'),
            border: const OutlineInputBorder(),
          ),
        ),
      ],
    );
  }

  Widget _buildActionButtons(ChoirController choirController) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('cancel')),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: ElevatedButton(
            onPressed: choirController.isLoading
                ? null
                : () => _updateChoir(choirController),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: choirController.isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : Text(context.tr('choirUpdateButton')),
          ),
        ),
      ],
    );
  }

  Future<void> _pickImage() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 70,
        maxWidth: 500,
        maxHeight: 500,
      );

      if (image != null) {
        if (kIsWeb) {
          final bytes = await image.readAsBytes();
          setState(() {
            _webImageBytes = bytes;
            _selectedImage = null;
          });
        } else {
          setState(() {
            _selectedImage = File(image.path);
            _webImageBytes = null;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${context.tr('choirErrorPickingImagePrefix')} ${e.toString()}',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _updateChoir(ChoirController choirController) async {
    try {
      // Validate required fields directly
      if (_nameController.text.trim().isEmpty) {
        Helpers.showErrorSnackbar(context.tr('choirNameRequiredError'));
        return;
      }

      Logger.debug('Original choir name: ${widget.choir.name}');
      Logger.debug('New name from controller: ${_nameController.text}');
      Logger.debug('Description controller: ${_descriptionController.text}');

      final updatedChoir = _choir.copyWith(
        name: _nameController.text.trim(),
        description: _descriptionController.text.trim(),
        updatedAt: DateTime.now(), // Set current time for update timestamp
        country: _location.country,
        diocese: _location.diocese,
        parish: _location.parish,
        decania: _decaniaController.text.trim(),
      );

      Logger.debug('Updated choir name: ${updatedChoir.name}');

      String? imageUrl = _currentImageUrl;

      // Upload new image if one was selected
      if (_webImageBytes != null || _selectedImage != null) {
        Logger.debug('Uploading new choir image...');
        try {
          if (kIsWeb && _webImageBytes != null) {
            // For web, we need to create a temporary XFile from bytes
            final tempFile = XFile.fromData(
              _webImageBytes!,
              name: 'choir_image_${widget.choir.id}.jpg',
              mimeType: 'image/jpeg',
            );
            imageUrl = await _choirService.uploadChoirImage(
              widget.choir.id,
              tempFile,
            );
          } else if (_selectedImage != null) {
            // For mobile platforms
            imageUrl = await _choirService.uploadChoirImageFromFile(
              widget.choir.id,
              _selectedImage!,
            );
          }

          if (imageUrl != null) {
            Logger.info('Image uploaded successfully: $imageUrl');
            setState(() {
              _currentImageUrl = imageUrl;
            });
          }
        } catch (e) {
          Logger.error('Image upload failed', e);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  '${context.tr('choirImageUploadFailedPrefix')} $e',
                ),
                backgroundColor: Colors.orange,
              ),
            );
          }
          // Continue with choir update even if image upload fails
        }
      }

      final success = await choirController.updateChoir(
        updatedChoir.copyWith(imageUrl: imageUrl),
      );

      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr('choirUpdatedSuccessMessage')),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              choirController.errorMessage ??
                  context.tr('choirUpdateFailedMessage'),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${context.tr('error')}: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _acronymController.dispose();
    _descriptionController.dispose();
    _decaniaController.dispose();
    super.dispose();
  }
}
