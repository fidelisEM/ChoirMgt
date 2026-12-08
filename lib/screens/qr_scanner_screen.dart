import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../controllers/attendance_controller.dart';
import '../controllers/auth_controller.dart';
import '../controllers/member_controller.dart';
import '../utils/app_translations.dart';
import '../utils/helpers.dart';

class QRScannerScreen extends StatefulWidget {
  const QRScannerScreen({
    super.key,
    required this.choirId,
    this.sessionId,
    this.onScanComplete,
  });
  final String choirId;
  final String? sessionId; // For attendance marking
  final Function(String)? onScanComplete;

  @override
  State<QRScannerScreen> createState() => _QRScannerScreenState();
}

class _QRScannerScreenState extends State<QRScannerScreen>
    with WidgetsBindingObserver {
  MobileScannerController cameraController = MobileScannerController();
  bool isScanning = true;
  bool isProcessing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    cameraController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    switch (state) {
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        return;
      case AppLifecycleState.resumed:
        cameraController.start();
        break;
      case AppLifecycleState.inactive:
        cameraController.stop();
        break;
    }
  }

  void _onDetect(BarcodeCapture capture) async {
    if (!isScanning || isProcessing) return;

    final List<Barcode> barcodes = capture.barcodes;
    for (final barcode in barcodes) {
      final String? code = barcode.rawValue;
      if (code != null) {
        setState(() {
          isProcessing = true;
        });

        await _processQRCode(code);

        setState(() {
          isProcessing = false;
        });

        break;
      }
    }
  }

  Future<void> _processQRCode(String qrData) async {
    try {
      // Parse QR data (format: registrationNumber|choirId)
      final parts = qrData.split('|');
      if (parts.length < 2) {
        _showError(context.tr('qrInvalidFormat'));
        return;
      }

      final registrationNumber = parts[0];
      final choirId = parts[1];

      // Verify choir ID matches
      if (choirId != widget.choirId) {
        _showError(context.tr('qrDifferentChoir'));
        return;
      }

      // Find member by registration number
      final member = await _findMemberByRegistrationNumber(registrationNumber);

      if (member == null) {
        _showError('${context.tr('qrMemberNotFound')}: $registrationNumber');
        return;
      }

      if (widget.sessionId != null) {
        // Mark attendance
        await _markAttendance(member, widget.sessionId!);
      } else {
        // Just show member info
        _showMemberInfo(member);
      }

      if (widget.onScanComplete != null) {
        widget.onScanComplete!(registrationNumber);
      }
    } catch (e) {
      _showError('${context.tr('qrProcessingError')}: $e');
    }
  }

  Future<Map<String, dynamic>?> _findMemberByRegistrationNumber(
    String registrationNumber,
  ) async {
    final memberController = Provider.of<MemberController>(
      context,
      listen: false,
    );

    // Find member in current members list
    for (final member in memberController.membersWithUserInfo) {
      if (member['registration_number'] == registrationNumber) {
        return member;
      }
    }

    return null;
  }

  Future<void> _markAttendance(
    Map<String, dynamic> member,
    String sessionId,
  ) async {
    final attendanceController = Provider.of<AttendanceController>(
      context,
      listen: false,
    );
    final authController = Provider.of<AuthController>(context, listen: false);

    // Check if already marked
    final existingRecord = attendanceController.getAttendanceRecord(
      member['id'],
    );
    if (existingRecord != null) {
      _showWarning(
        '${context.tr('qrAttendanceAlreadyMarked')} ${member['users']['full_name']}',
      );
      return;
    }

    final now = DateTime.now();

    // Record attendance with automatic time-based status determination
    final success = await attendanceController.recordAttendance(
      sessionId: sessionId,
      memberId: member['id'],
      userId: member['user_id'],
      recordedBy: authController.currentUser!.id,
      checkInTime: now,
      useTimeBasedStatus:
          true, // This will automatically determine Present/Late/Absent
    );

    if (success) {
      // Get the actual recorded status from the attendance controller
      final recordedRecord = attendanceController.getAttendanceRecord(
        member['id'],
      );
      final statusText =
          recordedRecord?.status.toString().split('.').last.toUpperCase() ??
          'RECORDED';

      Helpers.showSuccessSnackbar(
        '${member['users']['full_name']} ${context.tr('qrMarkedAs')} $statusText',
      );
      Get.back(result: true);
    } else {
      _showError(context.tr('qrMarkAttendanceFailed'));
    }
  }

  void _showMemberInfo(Map<String, dynamic> member) {
    final userData = member['users'] ?? {};
    final fullName = userData['full_name'] ?? context.tr('qrUnknown');
    final registrationNumber = member['registration_number'] ?? '';

    Get.dialog(
      AlertDialog(
        title: Text(context.tr('qrMemberFound')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${context.tr('name')}: $fullName'),
            Text('${context.tr('qrRegistration')}: $registrationNumber'),
            Text(
              '${context.tr('status')}: ${member['status'] ?? context.tr('qrUnknown')}',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: Text(context.tr('close')),
          ),
        ],
      ),
    );
  }

  void _showError(String message) {
    Helpers.showErrorSnackbar(message);
    setState(() {
      isScanning = true;
    });
  }

  void _showWarning(String message) {
    Helpers.showWarningSnackbar(message);
    setState(() {
      isScanning = true;
    });
  }

  void _toggleFlash() {
    cameraController.toggleTorch();
  }

  void _switchCamera() {
    cameraController.switchCamera();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(
          widget.sessionId != null
              ? context.tr('qrScanForAttendance')
              : context.tr('qrScanQrCode'),
        ),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        actions: [
          IconButton(icon: const Icon(Icons.flash_on), onPressed: _toggleFlash),
          IconButton(
            icon: const Icon(Icons.flip_camera_ios),
            onPressed: _switchCamera,
          ),
        ],
      ),
      body: Stack(
        children: [
          // Camera preview
          MobileScanner(controller: cameraController, onDetect: _onDetect),

          // Overlay
          _buildScanOverlay(),

          // Processing indicator
          if (isProcessing)
            Container(
              color: Colors.black54,
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const CircularProgressIndicator(color: Colors.white),
                    const SizedBox(height: 16),
                    Text(
                      context.tr('qrProcessing'),
                      style: const TextStyle(color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: Container(
        color: Colors.black,
        padding: const EdgeInsets.all(16),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.sessionId != null) ...[
                const Icon(
                  Icons.qr_code_scanner,
                  color: Colors.white,
                  size: 32,
                ),
                const SizedBox(height: 8),
                Text(
                  context.tr('qrScanMemberCodesHint'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  context.tr('qrPointCameraHint'),
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                  textAlign: TextAlign.center,
                ),
              ] else ...[
                Text(
                  context.tr('qrScanQrCode'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                ),
                Text(
                  context.tr('qrPointCameraAnyMemberHint'),
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildScanOverlay() {
    return Container(
      decoration: ShapeDecoration(
        shape: QRScannerOverlayShape(
          borderColor: Theme.of(context).colorScheme.primary,
          borderRadius: 10,
          borderLength: 30,
          borderWidth: 10,
          cutOutSize: 250,
        ),
      ),
    );
  }
}

class QRScannerOverlayShape extends ShapeBorder {
  const QRScannerOverlayShape({
    this.borderColor = Colors.white,
    this.borderWidth = 3.0,
    this.overlayColor = const Color.fromRGBO(0, 0, 0, 80),
    this.borderRadius = 0,
    this.borderLength = 40,
    this.cutOutSize = 250,
  });

  final Color borderColor;
  final double borderWidth;
  final Color overlayColor;
  final double borderRadius;
  final double borderLength;
  final double cutOutSize;

  @override
  EdgeInsetsGeometry get dimensions => const EdgeInsets.all(10);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) {
    return Path()
      ..fillType = PathFillType.evenOdd
      ..addPath(getOuterPath(rect), Offset.zero);
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    Path getLeftTopPath(Rect rect) {
      return Path()
        ..moveTo(rect.left, rect.bottom)
        ..lineTo(rect.left, rect.top + borderRadius)
        ..quadraticBezierTo(
          rect.left,
          rect.top,
          rect.left + borderRadius,
          rect.top,
        )
        ..lineTo(rect.right, rect.top);
    }

    return getLeftTopPath(rect)
      ..lineTo(rect.right, rect.bottom)
      ..lineTo(rect.left, rect.bottom)
      ..lineTo(rect.left, rect.top);
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final width = rect.width;
    final borderWidthSize = width / 2;
    final height = rect.height;
    final borderOffset = borderWidth / 2;
    final mBorderLength = borderLength > cutOutSize / 2 + borderWidth * 2
        ? borderWidthSize / 2
        : borderLength;
    final mCutOutSize = cutOutSize < width ? cutOutSize : width - borderOffset;

    final backgroundPaint = Paint()
      ..color = overlayColor
      ..style = PaintingStyle.fill;

    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = borderWidth;

    final boxPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.fill
      ..blendMode = BlendMode.dstOut;

    final cutOutRect = Rect.fromLTWH(
      rect.left + width / 2 - mCutOutSize / 2 + borderOffset,
      rect.top + height / 2 - mCutOutSize / 2 + borderOffset,
      mCutOutSize - borderOffset * 2,
      mCutOutSize - borderOffset * 2,
    );

    canvas
      ..saveLayer(rect, backgroundPaint)
      ..drawRect(rect, backgroundPaint)
      ..drawRRect(
        RRect.fromRectAndRadius(cutOutRect, Radius.circular(borderRadius)),
        boxPaint,
      )
      ..restore();

    // Draw corner borders
    final path = Path()
      ..moveTo(cutOutRect.left - borderOffset, cutOutRect.top + mBorderLength)
      ..lineTo(cutOutRect.left - borderOffset, cutOutRect.top + borderRadius)
      ..quadraticBezierTo(
        cutOutRect.left - borderOffset,
        cutOutRect.top - borderOffset,
        cutOutRect.left + borderRadius,
        cutOutRect.top - borderOffset,
      )
      ..lineTo(cutOutRect.left + mBorderLength, cutOutRect.top - borderOffset);

    canvas.drawPath(path, borderPaint);

    // Top right corner
    final path2 = Path()
      ..moveTo(cutOutRect.right - mBorderLength, cutOutRect.top - borderOffset)
      ..lineTo(cutOutRect.right - borderRadius, cutOutRect.top - borderOffset)
      ..quadraticBezierTo(
        cutOutRect.right + borderOffset,
        cutOutRect.top - borderOffset,
        cutOutRect.right + borderOffset,
        cutOutRect.top + borderRadius,
      )
      ..lineTo(cutOutRect.right + borderOffset, cutOutRect.top + mBorderLength);

    canvas.drawPath(path2, borderPaint);

    // Bottom right corner
    final path3 = Path()
      ..moveTo(
        cutOutRect.right + borderOffset,
        cutOutRect.bottom - mBorderLength,
      )
      ..lineTo(
        cutOutRect.right + borderOffset,
        cutOutRect.bottom - borderRadius,
      )
      ..quadraticBezierTo(
        cutOutRect.right + borderOffset,
        cutOutRect.bottom + borderOffset,
        cutOutRect.right - borderRadius,
        cutOutRect.bottom + borderOffset,
      )
      ..lineTo(
        cutOutRect.right - mBorderLength,
        cutOutRect.bottom + borderOffset,
      );

    canvas.drawPath(path3, borderPaint);

    // Bottom left corner
    final path4 = Path()
      ..moveTo(
        cutOutRect.left + mBorderLength,
        cutOutRect.bottom + borderOffset,
      )
      ..lineTo(cutOutRect.left + borderRadius, cutOutRect.bottom + borderOffset)
      ..quadraticBezierTo(
        cutOutRect.left - borderOffset,
        cutOutRect.bottom + borderOffset,
        cutOutRect.left - borderOffset,
        cutOutRect.bottom - borderRadius,
      )
      ..lineTo(
        cutOutRect.left - borderOffset,
        cutOutRect.bottom - mBorderLength,
      );

    canvas.drawPath(path4, borderPaint);
  }

  @override
  ShapeBorder scale(double t) {
    return QRScannerOverlayShape(
      borderColor: borderColor,
      borderWidth: borderWidth,
      overlayColor: overlayColor,
    );
  }
}
