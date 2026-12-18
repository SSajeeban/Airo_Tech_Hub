import 'package:camera/camera.dart';
import 'package:flutter_screen_recorder_kl/flutter_screen_recorder_kl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/localization/admin_localizations.dart';
import '../../../core/providers/app_providers.dart';

class RecordingScreen extends ConsumerStatefulWidget {
  const RecordingScreen({super.key});

  @override
  ConsumerState<RecordingScreen> createState() => _RecordingScreenState();
}

class _RecordingScreenState extends ConsumerState<RecordingScreen> {
  final _titleController = TextEditingController();
  final Set<_RecordingSource> _selectedSources = {};
  _RecordingDestination _destination = _RecordingDestination.cloud;
  _RecordArea _area = _RecordArea.full;
  _RecordAudio _audio = _RecordAudio.media;
  bool _showTouches = false;
  CameraController? _camera;
  bool _isRecording = false;
  bool _screenRecording = false;
  String? _savedPath;

  @override
  void dispose() {
    _titleController.dispose();
    _camera?.dispose();
    super.dispose();
  }

  void _toggleSource(_RecordingSource source) {
    setState(() {
      if (!_selectedSources.add(source)) {
        _selectedSources.remove(source);
      }
    });
  }

  Future<void> _startRecording(String language) async {
    String t(String en, String ta, String si) =>
        adminUiText(language, english: en, tamil: ta, sinhala: si);
    void say(String m) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(m)));
    }

    final wantScreen = _selectedSources.contains(_RecordingSource.screen);
    final wantCamera = _selectedSources.contains(_RecordingSource.camera);
    if (!wantScreen && !wantCamera) {
      say(
        t(
          'Select Camera or Screen to record. Whiteboard recording is not set up yet.',
          'பதிவு செய்ய கேமரா அல்லது திரையைத் தேர்ந்தெடுக்கவும். வெள்ளைப்பலகை பதிவு இன்னும் தயாராகவில்லை.',
          'පටිගත කිරීමට කැමරාව හෝ තිරය තෝරන්න. සුදු පුවරු පටිගත කිරීම තවම සකසා නැත.',
        ),
      );
      return;
    }
    if (wantScreen) {
      try {
        await FlutterScreenRecorderKl.instance.startRecording();
        if (!mounted) return;
        setState(() {
          _isRecording = true;
          _screenRecording = true;
          _savedPath = null;
        });
      } catch (e) {
        say(
          '${t('Could not start screen recording', 'திரைப் பதிவைத் தொடங்க முடியவில்லை', 'තිර පටිගත කිරීම ආරම්භ කළ නොහැක')}: $e',
        );
      }
      return;
    }
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        say(t('No camera found.', 'கேமரா இல்லை.', 'කැමරාවක් හමු නොවීය.'));
        return;
      }
      final controller = CameraController(
        cameras.first,
        ResolutionPreset.medium,
        enableAudio: _audio != _RecordAudio.none,
      );
      await controller.initialize();
      await controller.startVideoRecording();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _camera = controller;
        _isRecording = true;
        _screenRecording = false;
        _savedPath = null;
      });
    } catch (e) {
      say(
        '${t('Could not start recording', 'பதிவைத் தொடங்க முடியவில்லை', 'පටිගත කිරීම ආරම්භ කළ නොහැක')}: $e',
      );
    }
  }

  Future<void> _stopRecording(String language) async {
    void say(String m) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(m)));
    }

    if (!_isRecording) return;
    if (_screenRecording) {
      try {
        final path = await FlutterScreenRecorderKl.instance.stopRecording();
        if (!mounted) return;
        setState(() {
          _isRecording = false;
          _screenRecording = false;
          _savedPath = path;
        });
        say('Saved: $path');
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _isRecording = false;
          _screenRecording = false;
        });
        say('Could not stop recording: $e');
      }
      return;
    }
    final controller = _camera;
    if (controller == null) return;
    try {
      final file = await controller.stopVideoRecording();
      await controller.dispose();
      if (!mounted) return;
      setState(() {
        _camera = null;
        _isRecording = false;
        _savedPath = file.path;
      });
      say('Saved: ${file.path}');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _camera = null;
        _isRecording = false;
      });
      say('Could not stop recording: $e');
    }
  }

  Future<void> _showRecordOptions(String language) async {
    String t(String en, String ta, String si) =>
        adminUiText(language, english: en, tamil: ta, sinhala: si);
    var area = _area;
    var audio = _audio;
    var touches = _showTouches;
    final start = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(
            t(
              'Start recording?',
              'பதிவைத் தொடங்கவா?',
              'පටිගත කිරීම ආරම්භ කරමුද?',
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('Area to record', 'பதிவு செய்யும் பகுதி', 'පටිගත කරන කොටස'),
                ),
                const SizedBox(height: 8),
                SegmentedButton<_RecordArea>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: _RecordArea.full,
                      label: Text(
                        t('Full screen', 'முழுத் திரை', 'සම්පූර්ණ තිරය'),
                      ),
                    ),
                    ButtonSegment(
                      value: _RecordArea.partial,
                      label: Text(
                        t('Partial screen', 'பகுதித் திரை', 'අර්ධ තිරය'),
                      ),
                    ),
                  ],
                  selected: {area},
                  onSelectionChanged: (s) => setLocal(() => area = s.first),
                ),
                const SizedBox(height: 16),
                Text(
                  t('Audio to record', 'பதிவு செய்யும் ஒலி', 'පටිගත කරන ශබ්දය'),
                ),
                const SizedBox(height: 8),
                SegmentedButton<_RecordAudio>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: _RecordAudio.none,
                      label: Text(t('None', 'இல்லை', 'නැත')),
                    ),
                    ButtonSegment(
                      value: _RecordAudio.media,
                      label: Text(t('Media', 'மீடியா', 'මාධ්‍ය')),
                    ),
                    ButtonSegment(
                      value: _RecordAudio.mediaAndMic,
                      label: Text(
                        t('Media and mic', 'மீடியா + மைக்', 'මාධ්‍ය සහ මයික්'),
                      ),
                    ),
                  ],
                  selected: {audio},
                  onSelectionChanged: (s) => setLocal(() => audio = s.first),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    t(
                      'Show taps and touches',
                      'தொடுதல்களைக் காட்டு',
                      'ස්පර්ශ පෙන්වන්න',
                    ),
                  ),
                  value: touches,
                  onChanged: (v) => setLocal(() => touches = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(t('Cancel', 'ரத்து', 'අවලංගු කරන්න')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(
                t(
                  'Start recording',
                  'பதிவைத் தொடங்கு',
                  'පටිගත කිරීම ආරම්භ කරන්න',
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (start != true || !mounted) return;
    setState(() {
      _area = area;
      _audio = audio;
      _showTouches = touches;
    });
    _startRecording(language);
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(languageProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;
        final preview = _buildPreview(context, language);
        final settings = _buildSettings(context, language, colorScheme);

        return SingleChildScrollView(
          padding: EdgeInsets.all(isWide ? 24 : 16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1500),
              child: isWide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: preview),
                        const SizedBox(width: 24),
                        SizedBox(width: 320, child: settings),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [preview, const SizedBox(height: 16), settings],
                    ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPreview(BuildContext context, String language) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final selected = _selectedSources.isNotEmpty;
    final message = selected
        ? adminUiText(
            language,
            english:
                'Your selected content will appear in the recording preview.',
            tamil: 'தேர்ந்தெடுத்த உள்ளடக்கம் பதிவு முன்னோட்டத்தில் தோன்றும்.',
            sinhala: 'ඔබ තෝරාගත් අන්තර්ගතය පටිගත කිරීමේ පෙරදසුනේ දිස්වනු ඇත.',
          )
        : adminUiText(
            language,
            english: 'Turn on the camera, share your screen, or open the whiteboard.',
            tamil: 'கேமராவை இயக்கவும், திரையைப் பகிரவும் அல்லது வெள்ளைப்பலகையைத் திறக்கவும்.',
            sinhala: 'කැමරාව ක්‍රියාත්මක කරන්න, තිරය බෙදාගන්න, නැතහොත් සුදු පුවරුව විවෘත කරන්න.',
          );

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF0B1220)
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            if (_camera != null && _camera!.value.isInitialized)
              Positioned.fill(child: CameraPreview(_camera!)),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _savedPath != null ? 'Saved: $_savedPath' : message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isDark
                        ? const Color(0xFFADB5C2)
                        : theme.colorScheme.onSurfaceVariant,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettings(
    BuildContext context,
    String language,
    ColorScheme colorScheme,
  ) {
    return Card(
      elevation: 2,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              adminUiText(
                language,
                english: 'Recording',
                tamil: 'பதிவுகள்',
                sinhala: 'පටිගත කිරීම',
              ),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              adminUiText(
                language,
                english: 'Record on your own with the camera, your screen, the whiteboard, or all of them together.',
                tamil: 'கேமரா, திரை, வெள்ளைப்பலகை அல்லது அனைத்தையும் ஒன்றாகப் பதிவு செய்யுங்கள்.',
                sinhala: 'කැමරාව, තිරය, සුදු පුවරුව හෝ ඒ සියල්ල එකට භාවිතා කර පටිගත කරන්න.',
              ),
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            Text(
              adminUiText(
                language,
                english: 'Title',
                tamil: 'தலைப்பு',
                sinhala: 'මාතෘකාව',
              ),
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _titleController,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: adminUiText(
                  language,
                  english: 'Lesson title',
                  tamil: 'பாடத் தலைப்பு',
                  sinhala: 'පාඩමේ මාතෘකාව',
                ),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 18),
            _sectionLabel(
              context,
              colorScheme,
              adminUiText(
                language,
                english: 'Where should this recording be saved?',
                tamil: 'இந்தப் பதிவை எங்கே சேமிக்க வேண்டும்?',
                sinhala: 'මෙම පටිගත කිරීම සුරැකිය යුත්තේ කොහේද?',
              ),
            ),
            const SizedBox(height: 8),
            _ChoiceCard(
              title: adminUiText(
                language,
                english: 'Cloud',
                tamil: 'மேகம்',
                sinhala: 'වලාකුළ',
              ),
              subtitle: adminUiText(
                language,
                english: 'Library → Recordings',
                tamil: 'நூலகம் → பதிவுகள்',
                sinhala: 'පුස්තකාලය → පටිගත කිරීම්',
              ),
              selected: _destination == _RecordingDestination.cloud,
              onTap: () =>
                  setState(() => _destination = _RecordingDestination.cloud),
            ),
            const SizedBox(height: 8),
            _ChoiceCard(
              title: adminUiText(
                language,
                english: 'This device',
                tamil: 'இந்தச் சாதனம்',
                sinhala: 'මෙම උපාංගය',
              ),
              subtitle: adminUiText(
                language,
                english: 'Download the video file',
                tamil: 'வீடியோ கோப்பைப் பதிவிறக்கவும்',
                sinhala: 'වීඩියෝ ගොනුව බාගන්න',
              ),
              selected: _destination == _RecordingDestination.device,
              onTap: () =>
                  setState(() => _destination = _RecordingDestination.device),
            ),
            const SizedBox(height: 18),
            _sectionLabel(
              context,
              colorScheme,
              adminUiText(
                language,
                english: 'What to record',
                tamil: 'எதைப் பதிவு செய்ய வேண்டும்?',
                sinhala: 'පටිගත කළ යුත්තේ කුමක්ද?',
              ),
            ),
            const SizedBox(height: 8),
            _SourceCard(
              icon: Icons.videocam_outlined,
              title: adminUiText(
                language,
                english: 'Camera',
                tamil: 'கேமரா',
                sinhala: 'කැමරාව',
              ),
              subtitle: adminUiText(
                language,
                english: 'Your video',
                tamil: 'உங்கள் வீடியோ',
                sinhala: 'ඔබගේ වීඩියෝව',
              ),
              selected: _selectedSources.contains(_RecordingSource.camera),
              onTap: () => _toggleSource(_RecordingSource.camera),
            ),
            const SizedBox(height: 8),
            _SourceCard(
              icon: Icons.screen_share_outlined,
              title: adminUiText(
                language,
                english: 'Screen',
                tamil: 'திரை',
                sinhala: 'තිරය',
              ),
              subtitle: adminUiText(
                language,
                english: 'Choose a screen or window. It opens here.',
                tamil: 'திரை அல்லது சாளரத்தைத் தேர்ந்தெடுக்கவும்.',
                sinhala: 'තිරයක් හෝ කවුළුවක් තෝරන්න. එය මෙහි විවෘත වේ.',
              ),
              selected: _selectedSources.contains(_RecordingSource.screen),
              onTap: () => _toggleSource(_RecordingSource.screen),
            ),
            const SizedBox(height: 8),
            _SourceCard(
              icon: Icons.draw_outlined,
              title: adminUiText(
                language,
                english: 'Whiteboard',
                tamil: 'வெள்ளைப்பலகை',
                sinhala: 'සුදු පුවරුව',
              ),
              subtitle: adminUiText(
                language,
                english: 'Draw on the picture',
                tamil: 'படத்தின் மீது வரையுங்கள்',
                sinhala: 'රූපය මත අඳින්න',
              ),
              selected: _selectedSources.contains(_RecordingSource.whiteboard),
              onTap: () => _toggleSource(_RecordingSource.whiteboard),
            ),
            const SizedBox(height: 8),
            Text(
              adminUiText(
                language,
                english: 'Screen sharing depends on the phone or browser.',
                tamil:
                    'திரைப் பகிர்வு உங்கள் சாதனம் அல்லது உலாவியைப் பொறுத்தது.',
                sinhala:
                    'තිරය බෙදාගැනීම ඔබගේ දුරකථනය හෝ බ්‍රවුසරය මත රඳා පවතී.',
              ),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => _isRecording
                  ? _stopRecording(language)
                  : _showRecordOptions(language),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                adminUiText(
                  language,
                  english: _isRecording ? 'Stop recording' : 'Start recording',
                  tamil: 'பதிவைத் தொடங்கு',
                  sinhala: 'පටිගත කිරීම ආරම්භ කරන්න',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(
    BuildContext context,
    ColorScheme colorScheme,
    String label,
  ) => Text(
    label,
    style: Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: colorScheme.onSurfaceVariant),
  );
}

enum _RecordingDestination { cloud, device }

enum _RecordingSource { camera, screen, whiteboard }

enum _RecordArea { full, partial }

enum _RecordAudio { none, media, mediaAndMic }

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _OptionCard(
    title: title,
    subtitle: subtitle,
    selected: selected,
    onTap: onTap,
  );
}

class _SourceCard extends StatelessWidget {
  const _SourceCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _OptionCard(
    icon: icon,
    title: title,
    subtitle: subtitle,
    selected: selected,
    onTap: onTap,
  );
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({
    this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData? icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final borderColor = selected
        ? AppColors.accent
        : colorScheme.outlineVariant;

    return Material(
      color: selected
          ? AppColors.accent.withValues(alpha: 0.14)
          : colorScheme.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            border: Border.all(color: borderColor),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: colorScheme.onSurfaceVariant),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (selected)
                const Icon(
                  Icons.check_circle_outline,
                  color: AppColors.accent,
                  size: 18,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
