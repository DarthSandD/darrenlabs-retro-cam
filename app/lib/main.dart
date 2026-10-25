import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'filters.dart';

void main() {
  runApp(const RetroCamApp());
}

class RetroCamApp extends StatelessWidget {
  const RetroCamApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Retro Cam',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        colorScheme: ColorScheme.dark(primary: Colors.amber.shade300, secondary: Colors.amber.shade200),
        scaffoldBackgroundColor: Colors.black,
      ),
      home: const ViewfinderPage(filter: RetroFilter.classicSLR),
    );
  }
}

Future<Directory> _galleryDir() async {
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory('${docs.path}/retro_cam');
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

const _categories = ['Vintage 135', 'Vintage 120', 'Inst collection', 'Digital', 'Video looks'];

class PickerPage extends StatefulWidget {
  const PickerPage({super.key});
  @override
  State<PickerPage> createState() => _PickerPageState();
}

class _PickerPageState extends State<PickerPage> {
  final Set<RetroFilter> _hidden = {};

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Retro Cam'),
        backgroundColor: Colors.black,
        actions: [
          if (_hidden.isNotEmpty)
            TextButton(
              onPressed: () => setState(_hidden.clear),
              child: const Text('Show all'),
            ),
          IconButton(
            tooltip: 'Collage',
            icon: const Icon(Icons.grid_view),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const CollagePage()),
            ),
          ),
          IconButton(
            tooltip: 'What is new',
            icon: const Icon(Icons.info_outline),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const WhatsNewPage()),
            ),
          ),
          IconButton(
            tooltip: 'Album',
            icon: const Icon(Icons.photo_library),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AlbumPage()),
            ),
          ),
        ],
      ),
      body: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Tap a camera to use it in the viewfinder. The viewfinder stays large for every camera. Tap the eye to hide a camera from the strip.',
              style: TextStyle(color: Colors.white70),
            ),
          ),
          for (final category in _categories) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(category, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            for (final filter in RetroFilter.values.where((f) => f.category == category && !_hidden.contains(f)))
              ListTile(
                title: Text(filter.label),
                subtitle: Text(filter.hint),
                trailing: IconButton(
                  tooltip: 'Hide this camera',
                  icon: const Icon(Icons.visibility_off, size: 20),
                  onPressed: () => setState(() => _hidden.add(filter)),
                ),
                onTap: () => Navigator.of(context).pop(filter),
              ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class ViewfinderPage extends StatefulWidget {
  const ViewfinderPage({super.key, required this.filter});
  final RetroFilter filter;
  @override
  State<ViewfinderPage> createState() => _ViewfinderPageState();
}

class _ViewfinderPageState extends State<ViewfinderPage> {
  late RetroFilter _filter = widget.filter;
  List<CameraDescription> _cameras = [];
  CameraController? _controller;
  int _cameraIndex = 0;
  bool _flash = false;
  int _timerSeconds = 0;
  bool _grid = false;
  bool _showSliders = false;
  double _temp = 0;
  double _tint = 0;
  double _exposure = 0;
  int _countdown = 0;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (!mounted) return;
      setState(() {
        _cameras = cameras;
        _error = cameras.isEmpty ? 'No camera found on this device.' : null;
      });
      if (cameras.isNotEmpty) {
        await _startCamera(0);
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Camera unavailable: $e');
    }
  }

  Future<void> _startCamera(int index) async {
    final old = _controller;
    await old?.dispose();
    final controller = CameraController(_cameras[index], ResolutionPreset.high, enableAudio: false);
    try {
      await controller.initialize();
      await controller.setFlashMode(_flash ? FlashMode.always : FlashMode.off);
    } catch (e) {
      if (mounted) setState(() => _error = 'Camera failed to start: $e');
      return;
    }
    if (!mounted) return;
    setState(() {
      _controller = controller;
      _cameraIndex = index;
    });
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _capture() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _busy) return;
    setState(() => _busy = true);
    try {
      if (_timerSeconds > 0) {
        for (var i = _timerSeconds; i > 0; i--) {
          if (!mounted) return;
          setState(() => _countdown = i);
          await Future<void>.delayed(const Duration(seconds: 1));
        }
        if (mounted) setState(() => _countdown = 0);
      }
      final shot = await controller.takePicture();
      final bytes = await shot.readAsBytes();
      if (!mounted) return;
      await _openDarkroom(bytes);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Capture failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openDarkroom(Uint8List original) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DarkroomPage(
          originalBytes: original,
          filter: _filter,
          tempAdjust: _temp,
          tintAdjust: _tint,
          exposureAdjust: _exposure,
        ),
      ),
    );
  }

  Future<void> _importPhoto() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();
    await _openDarkroom(bytes);
  }

  Future<void> _openCameraManager() async {
    final chosen = await Navigator.of(context).push<RetroFilter>(
      MaterialPageRoute<RetroFilter>(builder: (_) => const PickerPage()),
    );
    if (chosen != null && mounted) setState(() => _filter = chosen);
  }

  Widget _overlayButton({required IconData icon, required VoidCallback? onPressed, Color? color, Widget? child}) {
    return Container(
      decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.black54),
      child: IconButton(icon: child ?? Icon(icon, color: color ?? Colors.white, size: 20), onPressed: onPressed),
    );
  }

  Widget _slider(String label, double value, ValueChanged<double> onChanged) {
    return Row(
      children: [
        SizedBox(width: 80, child: Text(label)),
        Expanded(
          child: Slider(value: value, min: -1, max: 1, divisions: 20, onChanged: onChanged),
        ),
        SizedBox(width: 44, child: Text(value.toStringAsFixed(1), textAlign: TextAlign.right)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_error != null)
                    Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)))
                  else if (controller != null && controller.value.isInitialized)
                    CameraPreview(controller)
                  else
                    const Center(child: CircularProgressIndicator()),
                  if (_grid) const _GridOverlay(),
                  if (_countdown > 0)
                    Center(child: Text('$_countdown', style: const TextStyle(fontSize: 96, fontWeight: FontWeight.bold))),
                  Positioned(
                    top: 8,
                    left: 8,
                    right: 8,
                    child: Row(
                      children: [
                        _overlayButton(icon: Icons.photo_library, onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AlbumPage()))),
                        const SizedBox(width: 6),
                        _overlayButton(icon: Icons.photo, onPressed: _importPhoto),
                        const Spacer(),
                        _overlayButton(icon: _flash ? Icons.flash_on : Icons.flash_off, color: _flash ? Colors.amber.shade300 : Colors.white, onPressed: () async {
                          setState(() => _flash = !_flash);
                          await controller?.setFlashMode(_flash ? FlashMode.always : FlashMode.off);
                        }),
                        const SizedBox(width: 6),
                        _overlayButton(icon: Icons.timer, onPressed: () => setState(() => _timerSeconds = _timerSeconds == 0 ? 3 : 0), child: Text(_timerSeconds == 0 ? 'Off' : '${_timerSeconds}s', style: TextStyle(color: _timerSeconds > 0 ? Colors.amber.shade300 : Colors.white, fontSize: 12))),
                        const SizedBox(width: 6),
                        _overlayButton(icon: Icons.grid_on, color: _grid ? Colors.amber.shade300 : Colors.white, onPressed: () => setState(() => _grid = !_grid)),
                        const SizedBox(width: 6),
                        _overlayButton(icon: Icons.cameraswitch, onPressed: _cameras.length > 1 ? () => _startCamera((_cameraIndex + 1) % _cameras.length) : null),
                        const SizedBox(width: 6),
                        _overlayButton(icon: Icons.tune, color: _showSliders ? Colors.amber.shade300 : Colors.white, onPressed: () => setState(() => _showSliders = !_showSliders)),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 12,
                    bottom: 12,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_filter.label, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, shadows: [Shadow(blurRadius: 4, color: Colors.black)])),
                        Text(_filter.hint, style: const TextStyle(color: Colors.white70, shadows: [Shadow(blurRadius: 4, color: Colors.black)])),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (_showSliders)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Column(
                  children: [
                    _slider('Temp', _temp, (v) => setState(() => _temp = v)),
                    _slider('Tint', _tint, (v) => setState(() => _tint = v)),
                    _slider('Exposure', _exposure, (v) => setState(() => _exposure = v)),
                  ],
                ),
              ),
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: RetroFilter.values.map((f) {
                  final selected = f == _filter;
                  return GestureDetector(
                    onTap: () => setState(() => _filter = f),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: selected ? Colors.amber.shade300 : Colors.transparent, width: 3))),
                      child: Text(f.label, style: TextStyle(fontWeight: selected ? FontWeight.bold : FontWeight.normal, color: selected ? Colors.white : Colors.white60)),
                    ),
                  );
                }).toList(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(tooltip: 'Album', icon: const Icon(Icons.photo_library, size: 28), onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AlbumPage()))),
                  GestureDetector(
                    onTap: _capture,
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 4), color: _busy ? Colors.white24 : Colors.white),
                      child: _busy ? const Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator(strokeWidth: 3)) : null,
                    ),
                  ),
                  IconButton(tooltip: 'Camera menu', icon: const Icon(Icons.menu, size: 28), onPressed: _openCameraManager),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GridOverlay extends StatelessWidget {
  const _GridOverlay();
  @override
  Widget build(BuildContext context) {
    Widget row() => Expanded(
          child: Row(
            children: [Expanded(child: Container()), Container(width: 1, color: Colors.white38), Expanded(child: Container()), Container(width: 1, color: Colors.white38), Expanded(child: Container())],
          ),
        );
    return IgnorePointer(
      child: Column(
        children: [row(), Container(height: 1, color: Colors.white38), row(), Container(height: 1, color: Colors.white38), row()],
      ),
    );
  }
}

class DarkroomPage extends StatefulWidget {
  const DarkroomPage({super.key, required this.originalBytes, required this.filter, this.tempAdjust = 0, this.tintAdjust = 0, this.exposureAdjust = 0});
  final Uint8List originalBytes;
  final RetroFilter filter;
  final double tempAdjust;
  final double tintAdjust;
  final double exposureAdjust;
  @override
  State<DarkroomPage> createState() => _DarkroomPageState();
}

class _DarkroomPageState extends State<DarkroomPage> {
  late RetroFilter _filter = widget.filter;
  Uint8List? _shown;
  bool _dateStamp = false;
  Uint8List? _doubleBytes;
  bool _lightLeak = false;
  bool _dust = false;
  bool _fisheye = false;
  bool _prism = false;
  bool _colorFlash = false;
  bool _nd = false;
  bool _beauty = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reprocess();
  }

  Future<void> _reprocess() async {
    setState(() => _busy = true);
    final out = await Future<Uint8List>(() => processPhotoBytes(
          widget.originalBytes,
          _filter,
          dateStamp: _dateStamp,
          dateText: todayStamp(DateTime.now()),
          doubleExposureBytes: _doubleBytes,
          tempAdjust: widget.tempAdjust,
          tintAdjust: widget.tintAdjust,
          exposureAdjust: widget.exposureAdjust,
          fisheye: _fisheye,
          lightLeak: _lightLeak,
          dust: _dust,
          prism: _prism,
          colorFlash: _colorFlash,
          nd: _nd,
          beauty: _beauty,
        ));
    if (mounted) {
      setState(() {
        _shown = out;
        _busy = false;
      });
    }
  }

  Future<void> _pickDouble() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    _doubleBytes = await picked.readAsBytes();
    await _reprocess();
  }

  Future<void> _save() async {
    final bytes = _shown;
    if (bytes == null) return;
    final dir = await _galleryDir();
    final name = 'retro_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await File('${dir.path}/$name').writeAsBytes(bytes);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved to Album')));
    }
  }

  Widget _effectSwitch(String label, bool value, ValueChanged<bool> onChanged) {
    return SwitchListTile(title: Text(label), value: value, dense: true, onChanged: (v) {
      onChanged(v);
      _reprocess();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Darkroom - ${_filter.label}'),
        backgroundColor: Colors.black,
        actions: [
          IconButton(tooltip: 'Double exposure', icon: const Icon(Icons.layers), onPressed: _pickDouble),
          IconButton(tooltip: 'Save', icon: const Icon(Icons.save), onPressed: _save),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: _busy || _shown == null
                  ? const CircularProgressIndicator()
                  : Image.memory(_shown!, fit: BoxFit.contain),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: RetroFilter.values.map((f) {
                final selected = f == _filter;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(f.label),
                    selected: selected,
                    selectedColor: Colors.amber.shade300,
                    labelStyle: TextStyle(color: selected ? Colors.black : Colors.white),
                    onSelected: (_) {
                      setState(() => _filter = f);
                      _reprocess();
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                _effectSwitch('Date stamp', _dateStamp, (v) => setState(() => _dateStamp = v)),
                _effectSwitch('Light leak', _lightLeak, (v) => setState(() => _lightLeak = v)),
                _effectSwitch('Dust', _dust, (v) => setState(() => _dust = v)),
                _effectSwitch('Fisheye lens', _fisheye, (v) => setState(() => _fisheye = v)),
                _effectSwitch('Prism lens', _prism, (v) => setState(() => _prism = v)),
                _effectSwitch('Colour flash', _colorFlash, (v) => setState(() => _colorFlash = v)),
                _effectSwitch('ND filter', _nd, (v) => setState(() => _nd = v)),
                _effectSwitch('Beauty smoothing', _beauty, (v) => setState(() => _beauty = v)),
                if (_doubleBytes != null)
                  TextButton(
                    onPressed: () {
                      setState(() => _doubleBytes = null);
                      _reprocess();
                    },
                    child: const Text('Remove double exposure'),
                  ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: ElevatedButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: const Text('Save to Album')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


class WhatsNewPage extends StatelessWidget {
  const WhatsNewPage({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('What is new'), backgroundColor: Colors.black),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          ListTile(title: Text('v3 - Derived from the full IPA inventory'), subtitle: Text('39 filters, Collage, and this changelog screen. No assets or code were taken from the IPA.')),
          ListTile(title: Text('v2 - Picker, Viewfinder, Darkroom'), subtitle: Text('Camera picker by category, large viewfinder, Darkroom reprocessing, and Album.')),
          ListTile(title: Text('v1 - First original camera'), subtitle: Text('Camera, six original filters, date stamp, double exposure, and gallery.')),
        ],
      ),
    );
  }
}

class CollagePage extends StatefulWidget {
  const CollagePage({super.key});
  @override
  State<CollagePage> createState() => _CollagePageState();
}

class _CollagePageState extends State<CollagePage> {
  final Set<String> _selected = {};
  Uint8List? _result;

  Future<List<File>> _files() async {
    final dir = await _galleryDir();
    final list = dir.listSync().whereType<File>().where((f) => f.path.toLowerCase().endsWith('.jpg')).toList();
    list.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
    return list;
  }

  Future<void> _create(List<File> files) async {
    final chosen = files.where((f) => _selected.contains(f.path)).toList();
    if (chosen.length < 2) return;
    final bytes = <Uint8List>[];
    for (final f in chosen) {
      bytes.add(await f.readAsBytes());
    }
    final collage = makeCollage(bytes);
    final dir = await _galleryDir();
    await File('${dir.path}/collage_${DateTime.now().millisecondsSinceEpoch}.jpg').writeAsBytes(collage);
    if (mounted) {
      setState(() => _result = collage);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Collage saved to Album')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Collage'), backgroundColor: Colors.black),
      body: FutureBuilder<List<File>>(
        future: _files(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final files = snap.data!;
          if (files.isEmpty) {
            return const Center(child: Text('Save at least 2 photos first, then come back here.', textAlign: TextAlign.center));
          }
          return Column(
            children: [
              if (_result != null)
                SizedBox(height: 180, child: Image.memory(_result!, fit: BoxFit.contain)),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text('Tap photos to select ${_selected.length} so far. Pick 2 or more, then create.'),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.all(8),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 4, mainAxisSpacing: 4),
                  itemCount: files.length,
                  itemBuilder: (context, i) {
                    final file = files[i];
                    final selected = _selected.contains(file.path);
                    return GestureDetector(
                      onTap: () => setState(() {
                        if (selected) {
                          _selected.remove(file.path);
                        } else {
                          _selected.add(file.path);
                        }
                      }),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.file(file, fit: BoxFit.cover),
                          if (selected) Container(color: Colors.amber.withValues(alpha: 0.4), child: const Icon(Icons.check_circle, color: Colors.white)),
                        ],
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: ElevatedButton.icon(
                  onPressed: _selected.length >= 2 ? () => _create(files) : null,
                  icon: const Icon(Icons.grid_view),
                  label: const Text('Create collage'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class AlbumPage extends StatefulWidget {
  const AlbumPage({super.key});
  @override
  State<AlbumPage> createState() => _AlbumPageState();
}

class _AlbumPageState extends State<AlbumPage> {
  Future<List<File>> _files() async {
    final dir = await _galleryDir();
    final list = dir.listSync().whereType<File>().where((f) => f.path.toLowerCase().endsWith('.jpg')).toList();
    list.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Album'), backgroundColor: Colors.black),
      body: FutureBuilder<List<File>>(
        future: _files(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final files = snap.data!;
          if (files.isEmpty) {
            return const Center(child: Text('No saved photos yet.\nTake one from a camera.', textAlign: TextAlign.center));
          }
          return GridView.builder(
            padding: const EdgeInsets.all(8),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 4, mainAxisSpacing: 4),
            itemCount: files.length,
            itemBuilder: (context, i) {
              final file = files[i];
              return GestureDetector(
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (_) => Dialog(
                    backgroundColor: Colors.black,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.file(file),
                        TextButton(
                          onPressed: () async {
                            await file.delete();
                            if (context.mounted) {
                              Navigator.of(context).pop();
                            }
                            setState(() {});
                          },
                          child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
                        ),
                      ],
                    ),
                  ),
                ),
                child: Image.file(file, fit: BoxFit.cover),
              );
            },
          );
        },
      ),
    );
  }
}
