import '../../theme/app_colors.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_form_builder/flutter_form_builder.dart';
import 'package:form_builder_validators/form_builder_validators.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../controllers/auth_controller.dart';
import '../../controllers/choir_controller.dart';
import '../../services/choir_service.dart';
import '../../utils/app_translations.dart';
import '../../widgets/page_column.dart';
import '../../utils/choir_codes.dart';
import '../../data/church_locations.dart';

class CreateChoirScreen extends StatefulWidget {
  const CreateChoirScreen({super.key});

  @override
  State<CreateChoirScreen> createState() => _CreateChoirScreenState();
}

class _CreateChoirScreenState extends State<CreateChoirScreen> {
  final _formKey = GlobalKey<FormBuilderState>();
  final ImagePicker _picker = ImagePicker();
  File? _selectedImage;
  Uint8List? _webImageBytes;
  XFile? _pickedImageFile;

  // Country search functionality
  final TextEditingController _countrySearchController =
      TextEditingController();
  String? _selectedCountry;
  bool _isCountryDropdownOpen = false;

  // Diocese search functionality
  final TextEditingController _dioceseSearchController =
      TextEditingController();
  String? _selectedDiocese;
  bool _isCustomDiocese = false;
  final TextEditingController _customDioceseController =
      TextEditingController();

  // Parish search functionality
  final TextEditingController _parishSearchController = TextEditingController();
  final TextEditingController _decaniaController = TextEditingController();
  String? _selectedParish;
  bool _isParishDropdownOpen = false;
  bool _isCustomParish = false;
  final TextEditingController _customParishController = TextEditingController();

  // Countries list with flags

  // Diocese data by country

  Future<void> _pickImage() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1000,
        maxHeight: 1000,
        imageQuality: 85,
      );

      if (image != null) {
        if (kIsWeb) {
          final bytes = await image.readAsBytes();
          setState(() {
            _selectedImage = File(image.path);
            _webImageBytes = bytes;
            _pickedImageFile = image;
          });
        } else {
          setState(() {
            _selectedImage = File(image.path);
            _webImageBytes = null;
            _pickedImageFile = image;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${context.tr('choirErrorPickingImagePrefix')} $e'),
          ),
        );
      }
    }
  }

  Future<void> _pickImageFromCamera() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1000,
        maxHeight: 1000,
        imageQuality: 85,
      );

      if (image != null) {
        if (kIsWeb) {
          final bytes = await image.readAsBytes();
          setState(() {
            _selectedImage = File(image.path);
            _webImageBytes = bytes;
            _pickedImageFile = image;
          });
        } else {
          setState(() {
            _selectedImage = File(image.path);
            _webImageBytes = null;
            _pickedImageFile = image;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${context.tr('choirErrorTakingPhotoPrefix')} $e'),
          ),
        );
      }
    }
  }

  void _showImagePicker() {
    showModalBottomSheet(
      context: context,
      builder: (BuildContext context) {
        return SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: Text(context.tr('choirGalleryLabel')),
                onTap: () {
                  Navigator.pop(context);
                  _pickImage();
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_camera),
                title: Text(context.tr('choirCameraLabel')),
                onTap: () {
                  Navigator.pop(context);
                  _pickImageFromCamera();
                },
              ),
              if (_selectedImage != null)
                ListTile(
                  leading: const Icon(Icons.delete),
                  title: Text(context.tr('choirRemoveImageLabel')),
                  onTap: () {
                    Navigator.pop(context);
                    setState(() {
                      _selectedImage = null;
                      _webImageBytes = null;
                      _pickedImageFile = null;
                    });
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  void _createChoir() async {
    if (_formKey.currentState?.saveAndValidate() ?? false) {
      final formData = _formKey.currentState!.value;
      final authController = Provider.of<AuthController>(
        context,
        listen: false,
      );
      final choirController = Provider.of<ChoirController>(
        context,
        listen: false,
      );

      // Upload image if selected. The choir doesn't have an id yet at this
      // point, so the upload path uses a temporary unique tag instead --
      // ChoirService only needs this for a unique filename, not a real FK.
      String? imageUrl;
      if (_pickedImageFile != null) {
        imageUrl = await ChoirService().uploadChoirImage(
          'new_${DateTime.now().millisecondsSinceEpoch}',
          _pickedImageFile!,
        );
        if (imageUrl == null && mounted) {
          Get.snackbar(
            context.tr('choirImageUploadFailedTitle'),
            context.tr('choirCreatingWithoutPhotoMessage'),
            backgroundColor: Colors.orange,
            colorText: Colors.white,
          );
        }
      }

      // Get parish name from either form field or custom controller
      String parishName;
      if (_isCustomParish) {
        parishName = _customParishController.text.trim();
      } else {
        parishName = formData['parish'] as String? ?? '';
      }

      // Get diocese name from either form field or custom controller
      String dioceseName;
      if (_isCustomDiocese) {
        dioceseName = _customDioceseController.text.trim();
      } else {
        dioceseName = formData['diocese'] ?? '';
      }

      final success = await choirController.createChoir(
        name: formData['name'] ?? '',
        description: formData['description'] ?? '',
        adminId: authController.currentUser!.id,
        acronym: formData['acronym'] as String? ?? '',
        leaderId: formData['leaderId'], // Optional: could be same as admin
        imageUrl: imageUrl,
        country: formData['country'] ?? '',
        diocese: dioceseName,
        parish: parishName,
        decania: _decaniaController.text.trim(),
      );

      if (success) {
        Get.back();
        Get.snackbar(
          context.tr('choirSuccessTitle'),
          context.tr('choirCreatedSuccessMessage'),
          backgroundColor: Colors.green,
          colorText: Colors.white,
        );
      } else {
        Get.snackbar(
          context.tr('error'),
          choirController.errorMessage ??
              context.tr('choirCreateFailedMessage'),
          backgroundColor: Colors.red,
          colorText: Colors.white,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('choirCreateNewTitle')),
        iconTheme: IconThemeData(color: AppColors.gray900),
        foregroundColor: Colors.black,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Get.back(),
        ),
      ),
      body: PageColumn(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: _showImagePicker,
                  child: Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      color: _selectedImage == null
                          ? Theme.of(context).colorScheme.primary
                          : null,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.primary,
                        width: 2,
                      ),
                    ),
                    child: _selectedImage == null
                        ? Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.add_photo_alternate,
                                size: 40,
                                color: Colors.white,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                context.tr('choirAddPhotoLabel'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          )
                        : ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: kIsWeb && _webImageBytes != null
                                ? Image.memory(
                                    _webImageBytes!,
                                    fit: BoxFit.cover,
                                    width: 120,
                                    height: 120,
                                  )
                                : !kIsWeb && _selectedImage != null
                                ? Image.file(
                                    _selectedImage!,
                                    fit: BoxFit.cover,
                                    width: 120,
                                    height: 120,
                                  )
                                : Container(
                                    width: 120,
                                    height: 120,
                                    color: AppColors.gray300,
                                    child: Icon(
                                      Icons.image,
                                      color: AppColors.gray500,
                                    ),
                                  ),
                          ),
                  ),
                ),

                const SizedBox(height: 24),

                Text(
                  context.tr('choirCreateNewTitle'),
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  context.tr('choirFillDetailsPrompt'),
                  style: TextStyle(color: AppColors.gray600, fontSize: 16),
                ),

                const SizedBox(height: 32),

                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: FormBuilder(
                      key: _formKey,
                      initialValue: const {
                        'name': '',
                        'acronym': '',
                        'description': '',
                        'country': '',
                        'diocese': '',
                        'parish': '',
                      },
                      child: Column(
                        children: [
                          FormBuilderTextField(
                            name: 'name',
                            decoration: InputDecoration(
                              labelText: context.tr('choirNameLabel'),
                              hintText: context.tr('choirEnterNameHint'),
                              prefixIcon: const Icon(Icons.music_note),
                            ),
                            validator: FormBuilderValidators.compose([
                              FormBuilderValidators.required(),
                              FormBuilderValidators.minLength(3),
                              FormBuilderValidators.maxLength(50),
                            ]),
                          ),

                          const SizedBox(height: 20),

                          // Becomes the first part of every member's ID.
                          FormBuilderTextField(
                            name: 'acronym',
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
                              helperText: context.tr('choirAcronymHelp'),
                              prefixIcon: const Icon(Icons.badge_outlined),
                            ),
                            validator: (value) {
                              final v = value ?? '';
                              if (v.trim().isEmpty) {
                                return context.tr('choirAcronymRequired');
                              }
                              if (!isValidAcronym(v)) {
                                return context.tr('choirAcronymInvalid');
                              }
                              return null;
                            },
                          ),

                          const SizedBox(height: 20),

                          FormBuilderTextField(
                            name: 'description',
                            decoration: InputDecoration(
                              labelText:
                                  '${context.tr('description')} (${context.tr('optional')})',
                              hintText: context.tr('choirDescribeChoirHint'),
                              prefixIcon: const Icon(Icons.description),
                            ),
                            maxLines: 3,
                            validator: FormBuilderValidators.maxLength(200),
                          ),

                          const SizedBox(height: 20),

                          // Searchable country dropdown
                          FormBuilderField<String>(
                            name: 'country',
                            validator: FormBuilderValidators.compose([
                              FormBuilderValidators.required(),
                            ]),
                            builder: (field) {
                              return Column(
                                children: [
                                  TextField(
                                    controller: _countrySearchController,
                                    readOnly: _selectedCountry != null,
                                    decoration: InputDecoration(
                                      labelText:
                                          '${context.tr('choirCountryLabel')} *',
                                      hintText:
                                          _selectedCountry ??
                                          context.tr(
                                            'choirSearchSelectCountryHint',
                                          ),
                                      prefixIcon: const Icon(Icons.public),
                                      suffixIcon: _selectedCountry != null
                                          ? IconButton(
                                              icon: const Icon(Icons.clear),
                                              onPressed: () {
                                                if (!mounted) return;
                                                setState(() {
                                                  _selectedCountry = null;
                                                  _countrySearchController
                                                      .clear();
                                                  _isCountryDropdownOpen =
                                                      false;
                                                  _selectedDiocese = null;
                                                  _dioceseSearchController
                                                      .clear();
                                                  _isCustomDiocese = false;
                                                  try {
                                                    _customDioceseController
                                                        .clear();
                                                  } catch (e) {
                                                    // Ignore clear errors during state changes
                                                  }
                                                });
                                                field.didChange('');
                                                _formKey
                                                    .currentState
                                                    ?.fields['diocese']
                                                    ?.didChange('');
                                                _formKey
                                                    .currentState
                                                    ?.fields['parish']
                                                    ?.didChange('');
                                              },
                                            )
                                          : IconButton(
                                              icon: Icon(
                                                _isCountryDropdownOpen
                                                    ? Icons.expand_less
                                                    : Icons.expand_more,
                                              ),
                                              onPressed: () {
                                                if (!mounted) return;
                                                setState(() {
                                                  _isCountryDropdownOpen =
                                                      !_isCountryDropdownOpen;
                                                });
                                              },
                                            ),
                                      border: const OutlineInputBorder(),
                                      errorText: field.errorText,
                                    ),
                                    onTap: () {
                                      if (mounted && _selectedCountry == null) {
                                        setState(() {
                                          _isCountryDropdownOpen = true;
                                        });
                                      }
                                    },
                                    onChanged: (value) {
                                      if (mounted) {
                                        setState(() {
                                          _isCountryDropdownOpen = true;
                                          _selectedCountry = null;
                                        });
                                        field.didChange('');
                                      }
                                    },
                                  ),

                                  if (_isCountryDropdownOpen) ...[
                                    const SizedBox(height: 8),
                                    Container(
                                      height: 200,
                                      decoration: BoxDecoration(
                                        border: Border.all(
                                          color: AppColors.gray500,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: ListView.builder(
                                        itemCount: _filteredCountries.length,
                                        itemBuilder: (context, index) {
                                          final country =
                                              _filteredCountries[index];
                                          return ListTile(
                                            dense: true,
                                            leading: Text(
                                              country['flag'] ?? '',
                                              style: const TextStyle(
                                                fontSize: 20,
                                              ),
                                            ),
                                            title: Text(
                                              country['name'] ??
                                                  context.tr(
                                                    'choirUnknownCountry',
                                                  ),
                                            ),
                                            onTap: () {
                                              if (!mounted) return;
                                              setState(() {
                                                _selectedCountry =
                                                    country['name'];
                                                _countrySearchController.text =
                                                    country['name'] ?? '';
                                                _isCountryDropdownOpen = false;
                                                _selectedDiocese = null;
                                                _dioceseSearchController
                                                    .clear();
                                                _isCustomDiocese = false;
                                                _customDioceseController
                                                    .clear();
                                              });
                                              if (mounted) {
                                                final countryName =
                                                    country['name'];
                                                if (countryName != null) {
                                                  field.didChange(countryName);
                                                }
                                                _formKey
                                                    .currentState
                                                    ?.fields['diocese']
                                                    ?.didChange('');
                                                _formKey
                                                    .currentState
                                                    ?.fields['parish']
                                                    ?.didChange('');
                                              }
                                            },
                                          );
                                        },
                                      ),
                                    ),
                                  ],
                                ],
                              );
                            },
                          ),

                          const SizedBox(height: 20),

                          // Simple diocese dropdown with custom option in list
                          FormBuilderDropdown<String>(
                            name: 'diocese',
                            decoration: InputDecoration(
                              labelText: context.tr(
                                'choirDioceseArchdioceseLabel',
                              ),
                              hintText: _selectedCountry == null
                                  ? context.tr('choirSelectCountryFirstHint')
                                  : context.tr(
                                      'choirSelectDioceseOrCustomHint',
                                    ),
                              prefixIcon: const Icon(Icons.account_balance),
                            ),
                            validator: (value) {
                              if (_isCustomDiocese) {
                                return null; // Custom diocese validation handled by TextFormField below
                              }
                              if (value == null ||
                                  value.isEmpty ||
                                  value == 'CUSTOM_DIOCESE') {
                                return context.tr(
                                  'choirPleaseSelectDioceseError',
                                );
                              }
                              return null;
                            },
                            items: _selectedCountry != null
                                ? [
                                    // Add custom diocese option at the top
                                    DropdownMenuItem<String>(
                                      value: 'CUSTOM_DIOCESE',
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.edit,
                                            size: 16,
                                            color: Colors.orange,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              context.tr(
                                                'choirEnterCustomDioceseLabel',
                                              ),
                                              style: TextStyle(
                                                color: AppColors.readable(
                                                  Colors.orange[700]!,
                                                ),
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    // Add separator
                                    const DropdownMenuItem<String>(
                                      value: null,
                                      enabled: false,
                                      child: Divider(height: 1),
                                    ),
                                    // Add all predefined dioceses
                                    ..._availableDioceses.map((diocese) {
                                      final isArchdiocese =
                                          diocese['type'] == 'Archdiocese';
                                      return DropdownMenuItem<String>(
                                        value: diocese['name'],
                                        child: Row(
                                          children: [
                                            Icon(
                                              isArchdiocese
                                                  ? Icons.account_balance
                                                  : Icons.location_city,
                                              size: 16,
                                              color: isArchdiocese
                                                  ? Colors.purple
                                                  : Colors.blue,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text.rich(
                                                TextSpan(
                                                  children: [
                                                    TextSpan(
                                                      text:
                                                          diocese['name'] ??
                                                          context.tr(
                                                            'choirUnknownDiocese',
                                                          ),
                                                    ),
                                                    TextSpan(
                                                      text:
                                                          ' (${diocese['type'] ?? 'Diocese'})',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        color: isArchdiocese
                                                            ? Colors.purple
                                                            : Colors.blue,
                                                        fontWeight:
                                                            FontWeight.w400,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                                maxLines: 1,
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }),
                                  ]
                                : [],
                            onChanged: (value) {
                              if (value == 'CUSTOM_DIOCESE') {
                                setState(() {
                                  _isCustomDiocese = true;
                                  _selectedDiocese = null;
                                  _customDioceseController.clear();
                                });
                                _formKey.currentState?.fields['parish']
                                    ?.didChange('');
                              } else if (value != null && mounted) {
                                setState(() {
                                  _selectedDiocese = value;
                                  _isCustomDiocese = false;
                                  _customDioceseController.clear();
                                });
                                _formKey.currentState?.fields['parish']
                                    ?.didChange('');
                              }
                            },
                          ),

                          // Show custom diocese input if custom was selected
                          if (_isCustomDiocese) ...[
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _customDioceseController,
                              decoration: InputDecoration(
                                labelText: context.tr(
                                  'choirCustomDioceseNameLabel',
                                ),
                                hintText: context.tr(
                                  'choirEnterDioceseNameHint',
                                ),
                                prefixIcon: const Icon(Icons.edit),
                                border: const OutlineInputBorder(),
                              ),
                              validator: (value) {
                                if (_isCustomDiocese &&
                                    (value == null || value.trim().isEmpty)) {
                                  return context.tr(
                                    'choirPleaseEnterDioceseNameError',
                                  );
                                }
                                return null;
                              },
                              onChanged: (value) {
                                if (mounted) {
                                  _formKey.currentState?.fields['parish']
                                      ?.didChange('');
                                }
                              },
                            ),
                          ],

                          const SizedBox(height: 20),

                          // Searchable parish dropdown with custom option
                          FormBuilderField<String>(
                            name: 'parish',
                            validator: (value) {
                              if (_isCustomParish) {
                                return null; // Custom parish validation handled by TextFormField below
                              }
                              if (value == null ||
                                  value.isEmpty ||
                                  value == 'CUSTOM_PARISH') {
                                return context.tr(
                                  'choirPleaseSelectParishError',
                                );
                              }
                              return null;
                            },
                            builder: (field) {
                              final hasSelection =
                                  _selectedCountry != null &&
                                  (_selectedDiocese != null ||
                                      (_isCustomDiocese &&
                                          _customDioceseController
                                              .text
                                              .isNotEmpty));

                              if (!hasSelection) {
                                return Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: AppColors.gray500,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.info,
                                        color: AppColors.gray500,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        context.tr(
                                          'choirSelectCountryDioceseFirstMessage',
                                        ),
                                        style: TextStyle(
                                          color: AppColors.gray500,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }

                              return Column(
                                children: [
                                  TextField(
                                    controller: _parishSearchController,
                                    readOnly: _selectedParish != null,
                                    decoration: InputDecoration(
                                      labelText:
                                          '${context.tr('choirParishLabel')} *',
                                      hintText:
                                          _selectedParish?.isNotEmpty == true
                                          ? _selectedParish
                                          : context.tr(
                                              'choirSearchSelectParishHint',
                                            ),
                                      prefixIcon: const Icon(Icons.church),
                                      suffixIcon: _selectedParish != null
                                          ? IconButton(
                                              icon: const Icon(Icons.clear),
                                              onPressed: () {
                                                if (!mounted) return;
                                                setState(() {
                                                  _selectedParish = null;
                                                  _parishSearchController
                                                      .clear();
                                                  _isParishDropdownOpen = false;
                                                });
                                                field.didChange('');
                                              },
                                            )
                                          : IconButton(
                                              icon: Icon(
                                                _isParishDropdownOpen
                                                    ? Icons.expand_less
                                                    : Icons.expand_more,
                                              ),
                                              onPressed: () {
                                                if (!mounted) return;
                                                setState(() {
                                                  _isParishDropdownOpen =
                                                      !_isParishDropdownOpen;
                                                });
                                              },
                                            ),
                                      border: const OutlineInputBorder(),
                                      errorText: field.errorText,
                                    ),
                                    onTap: () {
                                      if (mounted && _selectedParish == null) {
                                        setState(() {
                                          _isParishDropdownOpen = true;
                                        });
                                      }
                                    },
                                    onChanged: (value) {
                                      if (mounted && !_isParishDropdownOpen) {
                                        setState(() {
                                          _isParishDropdownOpen = true;
                                        });
                                      }
                                    },
                                  ),

                                  if (_isParishDropdownOpen) ...[
                                    const SizedBox(height: 8),
                                    Container(
                                      constraints: const BoxConstraints(
                                        maxHeight: 200,
                                      ),
                                      decoration: BoxDecoration(
                                        border: Border.all(
                                          color: AppColors.gray500,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: ListView(
                                        shrinkWrap: true,
                                        children: [
                                          // Add custom parish option at the top
                                          ListTile(
                                            dense: true,
                                            leading: const Icon(
                                              Icons.edit,
                                              size: 16,
                                              color: Colors.orange,
                                            ),
                                            title: Text(
                                              context.tr(
                                                'choirEnterCustomParishLabel',
                                              ),
                                              style: TextStyle(
                                                color: AppColors.readable(
                                                  Colors.orange[700]!,
                                                ),
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                            onTap: () {
                                              setState(() {
                                                _isCustomParish = true;
                                                _selectedParish = null;
                                                _customParishController.clear();
                                                _isParishDropdownOpen = false;
                                              });
                                              field.didChange('');
                                            },
                                          ),
                                          const Divider(height: 1),
                                          // Add all available parishes
                                          ..._filteredParishes.map((parish) {
                                            return ListTile(
                                              dense: true,
                                              leading: const Icon(
                                                Icons.church,
                                                size: 16,
                                                color: Colors.blue,
                                              ),
                                              title: Text(
                                                parish,
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                                maxLines: 1,
                                              ),
                                              onTap: () {
                                                if (!mounted || parish.isEmpty)
                                                  return;
                                                setState(() {
                                                  _selectedParish = parish;
                                                  _parishSearchController.text =
                                                      parish;
                                                  _isParishDropdownOpen = false;
                                                  _isCustomParish = false;
                                                });
                                                if (mounted) {
                                                  field.didChange(parish);
                                                }
                                              },
                                            );
                                          }),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              );
                            },
                          ),

                          // Show custom parish input if custom was selected
                          if (_isCustomParish) ...[
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _customParishController,
                              decoration: InputDecoration(
                                labelText: context.tr(
                                  'choirCustomParishNameLabel',
                                ),
                                hintText: context.tr(
                                  'choirEnterParishNameHint',
                                ),
                                prefixIcon: const Icon(Icons.edit),
                                border: const OutlineInputBorder(),
                              ),
                              validator: (value) {
                                if (_isCustomParish &&
                                    (value == null || value.trim().isEmpty)) {
                                  return context.tr(
                                    'choirPleaseEnterParishNameError',
                                  );
                                }
                                return null;
                              },
                            ),
                          ],

                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _decaniaController,
                            decoration: InputDecoration(
                              labelText: context.tr('choirDecaniaLabel'),
                              helperText: context.tr('choirDecaniaHelp'),
                              prefixIcon: const Icon(Icons.holiday_village),
                              border: const OutlineInputBorder(),
                            ),
                          ),

                          const SizedBox(height: 32),

                          Consumer<ChoirController>(
                            builder: (context, choirController, child) {
                              return SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed: choirController.isLoading
                                      ? null
                                      : _createChoir,
                                  child: choirController.isLoading
                                      ? const SizedBox(
                                          height: 20,
                                          width: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : Text(context.tr('choirCreateButton')),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.tr('choirNoteLabel'),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                context.tr('choirAdminNoteMessage'),
                                style: TextStyle(
                                  color: AppColors.gray600,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Get filtered countries based on search text
  List<Map<String, String>> get _filteredCountries {
    if (_countrySearchController.text.isEmpty) {
      return churchCountries;
    }
    return churchCountries.where((country) {
      final name = country['name'];
      return name != null &&
          name.toLowerCase().contains(
            _countrySearchController.text.toLowerCase(),
          );
    }).toList();
  }

  // Get dioceses for selected country
  List<Map<String, String>> get _availableDioceses {
    if (_selectedCountry == null || _selectedCountry!.isEmpty) {
      return [];
    }
    return dioceseByCountry[_selectedCountry!] ?? [];
  }

  // Get available parishes for selected country and diocese
  List<String> _getAvailableParishes() {
    // Handle both predefined and custom diocese
    final diocese = _isCustomDiocese
        ? _customDioceseController.text.trim()
        : _selectedDiocese;
    return parishesFor(
      _selectedCountry,
      diocese,
      customDiocese: _isCustomDiocese,
    );
  }

  // Get filtered parishes based on search text
  List<String> get _filteredParishes {
    final availableParishes = _getAvailableParishes();
    if (_parishSearchController.text.isEmpty) {
      return availableParishes;
    } else {
      return availableParishes.where((parish) {
        return parish.toLowerCase().contains(
          _parishSearchController.text.toLowerCase(),
        );
      }).toList();
    }
  }

  @override
  void initState() {
    super.initState();
    // Initialize controllers and state
    _selectedCountry = null;
    _selectedDiocese = null;
    _isCountryDropdownOpen = false;
    _isCustomDiocese = false;
  }

  @override
  void dispose() {
    _countrySearchController.dispose();
    _dioceseSearchController.dispose();
    _customDioceseController.dispose();
    _decaniaController.dispose();
    super.dispose();
  }
}
