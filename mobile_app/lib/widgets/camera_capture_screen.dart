import 'dart:async';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class _Shot {
  final XFile file;
  final Uint8List bytes;
  const _Shot(this.file, this.bytes);
}

/// Écran caméra : webcam sur PC, caméra arrière sur téléphone.
/// L'assuré peut prendre plusieurs photos de suite, puis « Terminer ».
/// Renvoie la liste des photos prises (liste vide s'il n'en a pris aucune).
class CameraCaptureScreen extends StatefulWidget {
  const CameraCaptureScreen({super.key});

  @override
  State<CameraCaptureScreen> createState() => _CameraCaptureScreenState();
}

class _CameraCaptureScreenState extends State<CameraCaptureScreen>
    with WidgetsBindingObserver {
  List<CameraDescription> _cameras = const [];
  CameraController? _controller;
  int _cameraIndex = 0;
  int _initSeq = 0;
  bool _initializing = true;
  bool _taking = false;
  String? _error;
  final List<_Shot> _shots = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_init());
  }

  @override
  void dispose() {
    _initSeq++;
    WidgetsBinding.instance.removeObserver(this);
    final c = _controller;
    _controller = null;
    if (c != null) {
      unawaited(c.dispose());
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (kIsWeb) return;

    if (state == AppLifecycleState.inactive) {
      if (_initializing) return;
      _initSeq++;
      final c = _controller;
      _controller = null;
      if (c != null) {
        unawaited(c.dispose());
        if (mounted) setState(() {});
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_controller == null && _error == null && !_initializing) {
        unawaited(_init(index: _cameraIndex));
      }
    }
  }

  String _cameraErrorText(Object error) {
    final text = (error is CameraException
            ? '${error.code} ${error.description ?? ''}'
            : error.toString())
        .toLowerCase();
    if (text.contains('denied') ||
        text.contains('notallowed') ||
        text.contains('permission')) {
      return 'L’accès à la caméra a été refusé. Autorisez la caméra dans '
          'votre navigateur (icône cadenas) ou dans les paramètres de l’appareil.';
    }
    if (text.contains('notfound') ||
        text.contains('nocamera') ||
        text.contains('no camera')) {
      return 'Aucune caméra n’a été détectée sur cet appareil.';
    }
    return 'La caméra intégrée n’est pas disponible ici. '
        'Dans un navigateur, elle demande une connexion sécurisée '
        '(HTTPS ou localhost) et votre autorisation.';
  }

  Future<void> _init({int? index}) async {
    final seq = ++_initSeq;
    if (!mounted) return;
    setState(() {
      _initializing = true;
      _error = null;
    });

    final previous = _controller;
    _controller = null;
    if (previous != null) {
      await previous.dispose();
    }

    try {
      if (_cameras.isEmpty) {
        _cameras = await availableCameras();
      }
      if (seq != _initSeq || !mounted) return;

      if (_cameras.isEmpty) {
        setState(() {
          _error = 'Aucune caméra n’a été détectée sur cet appareil.';
          _initializing = false;
        });
        return;
      }

      var selected = index ?? 0;
      if (index == null) {
        final back = _cameras
            .indexWhere((c) => c.lensDirection == CameraLensDirection.back);
        selected = back >= 0 ? back : 0;
      }
      if (selected < 0 || selected >= _cameras.length) {
        selected = 0;
      }

      final controller = CameraController(
        _cameras[selected],
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();

      if (seq != _initSeq || !mounted) {
        await controller.dispose();
        return;
      }

      setState(() {
        _controller = controller;
        _cameraIndex = selected;
        _initializing = false;
      });
    } catch (error) {
      debugPrint('CAMERA_ERROR: $error');
      if (seq != _initSeq || !mounted) return;
      setState(() {
        _controller = null;
        _error = _cameraErrorText(error);
        _initializing = false;
      });
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _initializing || _taking) return;
    await _init(index: (_cameraIndex + 1) % _cameras.length);
  }

  Future<void> _capture() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _taking) {
      return;
    }
    setState(() => _taking = true);
    try {
      final file = await controller.takePicture();
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() => _shots.add(_Shot(file, bytes)));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Impossible de prendre la photo : $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _taking = false);
    }
  }

  /// Appareil photo du système (téléphone) ou sélecteur de fichier (PC).
  Future<void> _systemCamera() async {
    if (_taking) return;
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 90,
        maxWidth: 2000,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() => _shots.add(_Shot(file, bytes)));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Impossible d’ouvrir l’appareil photo : $error')),
        );
      }
    }
  }

  Future<void> _previewShot(int index) async {
    if (index < 0 || index >= _shots.length) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        if (index < 0 || index >= _shots.length) {
          return const SizedBox.shrink();
        }
        final shot = _shots[index];
        return Dialog(
          backgroundColor: const Color(0xFF111827),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Photo ${index + 1} / ${_shots.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 420),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(shot.bytes, fit: BoxFit.contain),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFF87171),
                      ),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        if (mounted && index >= 0 && index < _shots.length) {
                          setState(() => _shots.removeAt(index));
                        }
                      },
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: const Text('Supprimer'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('OK'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _finish() {
    if (_taking) return;
    Navigator.of(context).pop(_shots.map((s) => s.file).toList());
  }

  Widget _buildError() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          margin: const EdgeInsets.all(20),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF111827),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.no_photography_outlined,
                  size: 32,
                  color: Colors.white70,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _error ?? '',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _taking ? null : _systemCamera,
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Utiliser l’appareil photo du système'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(color: Colors.white.withValues(alpha: 0.24)),
                  ),
                  onPressed: _initializing ? null : () => unawaited(_init()),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Réessayer la caméra'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreview() {
    if (_initializing) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }
    if (_error != null) return _buildError();
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Container(
          color: const Color(0xFF090D16),
          child: Center(child: CameraPreview(controller)),
        ),
      ),
    );
  }

  Widget _buildShotsStrip() {
    if (_shots.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Text(
          'Prenez une ou plusieurs photos, puis appuyez sur Terminer.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white54, fontSize: 12.5),
        ),
      );
    }
    return Container(
      height: 86,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _shots.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          return Stack(
            children: [
              GestureDetector(
                onTap: () => unawaited(_previewShot(i)),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white30),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: Image.memory(
                      _shots[i].bytes,
                      width: 66,
                      height: 66,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 3,
                right: 3,
                child: InkWell(
                  onTap: () => setState(() => _shots.removeAt(i)),
                  child: const CircleAvatar(
                    radius: 10,
                    backgroundColor: Colors.black87,
                    child: Icon(Icons.close, size: 12, color: Colors.white),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildControls() {
    final cameraReady = _error == null &&
        !_initializing &&
        _controller != null &&
        _controller!.value.isInitialized;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
      decoration: BoxDecoration(
        color: const Color(0xFF0B0F19),
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _shots.isEmpty
                      ? 'Aucune photo'
                      : '${_shots.length} photo(s) prise(s)',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
                if (_shots.isNotEmpty)
                  const Text(
                    'Touchez pour agrandir',
                    style: TextStyle(color: Colors.white54, fontSize: 11.5),
                  ),
              ],
            ),
          ),
          GestureDetector(
            onTap: cameraReady && !_taking ? () => unawaited(_capture()) : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: 74,
              height: 74,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: cameraReady ? Colors.white : Colors.white24,
                border: Border.all(
                  color: cameraReady
                      ? const Color(0xFF60A5FA)
                      : Colors.white38,
                  width: 4,
                ),
                boxShadow: cameraReady
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.4),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: _taking
                  ? const Padding(
                      padding: EdgeInsets.all(22),
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        color: Color(0xFF2563EB),
                      ),
                    )
                  : const Icon(
                      Icons.camera_alt_rounded,
                      color: Color(0xFF0F172A),
                      size: 30,
                    ),
            ),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: (_shots.isEmpty || _taking) ? null : _finish,
                child: Text(
                  _shots.isEmpty ? 'Terminer' : 'Terminer (${_shots.length})',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _finish();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF05080F),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0B0F19),
          foregroundColor: Colors.white,
          elevation: 0,
          title: const Text(
            'Prendre des photos',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          leading: IconButton(
            tooltip: 'Fermer',
            icon: const Icon(Icons.close),
            onPressed: _finish,
          ),
          actions: [
            IconButton(
              tooltip: 'Appareil photo système',
              icon: const Icon(Icons.photo_camera_outlined),
              onPressed: _taking ? null : () => unawaited(_systemCamera()),
            ),
            if (_cameras.length > 1 && _error == null)
              IconButton(
                tooltip: 'Changer de caméra',
                icon: const Icon(Icons.cameraswitch_outlined),
                onPressed: (_initializing || _taking)
                    ? null
                    : () => unawaited(_switchCamera()),
              ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(child: _buildPreview()),
              _buildShotsStrip(),
              _buildControls(),
            ],
          ),
        ),
      ),
    );
  }
}