import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/remote/llm_client.dart';
import '../../../domain/llm/llm_models.dart';
import '../../../domain/llm/llm_providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../theme/app_spacing.dart';
import '../../theme/components/app_text_field.dart';

/// Configuração do resumo por IA (opt-in, desligado por padrão). Ligar exige
/// aceitar o aviso de privacidade: títulos/resumos/interesses (e, no
/// "Resumir esta matéria", o texto lido) vão para o endpoint configurado.
class AiSettingsScreen extends ConsumerStatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  ConsumerState<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends ConsumerState<AiSettingsScreen> {
  final _baseUrl = TextEditingController();
  final _model = TextEditingController();
  final _key = TextEditingController();
  final _interests = TextEditingController();
  bool _loaded = false;
  bool _keySaved = false;
  String? _testResult;
  bool _testing = false;

  @override
  void dispose() {
    _baseUrl.dispose();
    _model.dispose();
    _key.dispose();
    _interests.dispose();
    super.dispose();
  }

  Future<void> _load(LlmSettings s) async {
    _loaded = true;
    _baseUrl.text = s.baseUrl;
    _model.text = s.model;
    _interests.text = s.interests;
    _keySaved =
        (await ref.read(llmKeyStoreProvider).read())?.isNotEmpty ?? false;
    if (mounted) setState(() {});
  }

  LlmSettings _current(LlmSettings s) => s.copyWith(
        baseUrl: _baseUrl.text,
        model: _model.text,
        interests: _interests.text,
      );

  Future<void> _save(LlmSettings s) async {
    await ref.read(llmSettingsRepositoryProvider).save(_current(s));
    if (_key.text.trim().isNotEmpty) {
      await ref.read(llmKeyStoreProvider).write(_key.text);
      _key.clear();
      _keySaved = true;
    }
    if (mounted) setState(() {});
  }

  Future<void> _toggle(LlmSettings s, bool on) async {
    final l10n = AppLocalizations.of(context)!;
    if (on && !s.privacyAcknowledged) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.privacy_tip_outlined),
          title: Text(l10n.aiPrivacyTitle),
          content: Text(l10n.aiPrivacyBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.actionCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(l10n.aiPrivacyAccept),
            ),
          ],
        ),
      );
      if (ok != true) return;
      await ref.read(llmSettingsRepositoryProvider).save(
            _current(s).copyWith(enabled: true, privacyAcknowledged: true),
          );
      return;
    }
    await ref
        .read(llmSettingsRepositoryProvider)
        .save(_current(s).copyWith(enabled: on));
  }

  Future<void> _test(LlmSettings s) async {
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _testing = true;
      _testResult = null;
    });
    await _save(s);
    String result;
    try {
      await ref.read(llmServiceProvider).testConnection();
      result = l10n.aiTestOk;
    } on LlmException catch (e) {
      result = l10n.aiTestFail(
          e.detail == null ? e.message : '${e.message}: ${e.detail}');
    }
    if (mounted) {
      setState(() {
        _testing = false;
        _testResult = result;
      });
    }
  }

  Future<void> _pickModel(LlmSettings s) async {
    final l10n = AppLocalizations.of(context)!;
    await _save(s);
    final List<String> models;
    try {
      models = await ref.read(llmServiceProvider).listModels();
    } on LlmException catch (e) {
      if (mounted) {
        setState(() => _testResult = l10n.aiTestFail(e.detail ?? e.message));
      }
      return;
    }
    if (!mounted) return;
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(l10n.aiModel),
        children: [
          for (final m in models)
            SimpleDialogOption(
              onPressed: () => Navigator.of(ctx).pop(m),
              child: Text(m),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    _model.text = picked;
    await _save(ref.read(llmSettingsProvider).valueOrNull ?? s);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final theme = Theme.of(context);
    final settingsAsync = ref.watch(llmSettingsProvider);
    final s = settingsAsync.valueOrNull ?? LlmSettings.defaults;
    if (!_loaded && settingsAsync.hasValue) _load(s);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsAiTitle)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: EdgeInsets.all(spacing.md),
            children: [
              Card(
                color: theme.colorScheme.secondaryContainer,
                child: Padding(
                  padding: EdgeInsets.all(spacing.md),
                  child: Text(
                    l10n.aiPrivacyBody,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.aiEnable),
                value: s.enabled,
                onChanged: (v) => _toggle(s, v),
              ),
              SizedBox(height: spacing.sm),
              AppTextField(
                controller: _baseUrl,
                label: l10n.aiBaseUrl,
                helperText: l10n.aiBaseUrlHelp,
                keyboardType: TextInputType.url,
              ),
              SizedBox(height: spacing.md),
              AppTextField(controller: _model, label: l10n.aiModel),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => _pickModel(s),
                  icon: const Icon(Icons.list_alt_outlined),
                  label: Text(l10n.aiListModels),
                ),
              ),
              SizedBox(height: spacing.md),
              AppTextField(
                controller: _key,
                label: l10n.aiApiKey,
                helperText: _keySaved ? l10n.aiApiKeySaved : l10n.aiApiKeyHelp,
                obscureText: true,
              ),
              SizedBox(height: spacing.md),
              AppTextField(
                controller: _interests,
                label: l10n.aiInterests,
                helperText: l10n.aiInterestsHelp,
              ),
              SizedBox(height: spacing.md),
              Text(l10n.aiItemsPerEdition(s.itemsPerEdition),
                  style: theme.textTheme.titleSmall),
              Slider(
                value: s.itemsPerEdition.toDouble(),
                min: LlmSettings.minItems.toDouble(),
                max: LlmSettings.maxItems.toDouble(),
                divisions: 9,
                label: '${s.itemsPerEdition}',
                onChanged: (v) => ref
                    .read(llmSettingsRepositoryProvider)
                    .save(_current(s).copyWith(itemsPerEdition: v.round())),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.aiDigestAuto),
                subtitle: Text(l10n.aiDigestAutoHelp),
                value: s.digestAuto,
                onChanged: (v) => ref
                    .read(llmSettingsRepositoryProvider)
                    .save(_current(s).copyWith(digestAuto: v)),
              ),
              SizedBox(height: spacing.md),
              Wrap(
                spacing: spacing.sm,
                runSpacing: spacing.sm,
                children: [
                  FilledButton(
                    onPressed: () => _save(s),
                    child: Text(l10n.rulesSave),
                  ),
                  OutlinedButton.icon(
                    onPressed: _testing ? null : () => _test(s),
                    icon: _testing
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.network_check),
                    label: Text(l10n.aiTest),
                  ),
                  if (_keySaved)
                    TextButton(
                      onPressed: () async {
                        await ref.read(llmKeyStoreProvider).write(null);
                        setState(() => _keySaved = false);
                      },
                      child: Text(l10n.aiRemoveKey),
                    ),
                ],
              ),
              if (_testResult != null)
                Padding(
                  padding: EdgeInsets.only(top: spacing.sm),
                  child: Text(_testResult!),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
