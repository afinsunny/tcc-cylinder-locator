import 'package:material_ui/material_ui.dart';

/// Free-text field that also offers earlier values as you type
/// (used for godown and slot names on the Scan screen).
class SuggestField extends StatefulWidget {
  final TextEditingController controller;
  final List<String> options;
  final String label;
  final String? hint;
  final IconData icon;
  final ValueChanged<String>? onChanged;

  const SuggestField({
    super.key,
    required this.controller,
    required this.options,
    required this.label,
    this.hint,
    required this.icon,
    this.onChanged,
  });

  @override
  State<SuggestField> createState() => _SuggestFieldState();
}

class _SuggestFieldState extends State<SuggestField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<String>(
      textEditingController: widget.controller,
      focusNode: _focus,
      optionsBuilder: (v) {
        final q = v.text.trim().toLowerCase();
        return widget.options.where(
          (o) =>
              o.toLowerCase() != q &&
              (q.isEmpty || o.toLowerCase().contains(q)),
        );
      },
      onSelected: (v) => widget.onChanged?.call(v),
      fieldViewBuilder: (context, ctrl, focus, onSubmit) => TextField(
        controller: ctrl,
        focusNode: focus,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          border: const OutlineInputBorder(),
          prefixIcon: Icon(widget.icon),
        ),
        onChanged: widget.onChanged,
        onSubmitted: (_) => onSubmit(),
      ),
      optionsViewBuilder: (context, onSelect, options) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 4,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240, maxWidth: 320),
            child: ListView(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              children: [
                for (final o in options)
                  ListTile(
                    dense: true,
                    title: Text(o),
                    onTap: () => onSelect(o),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
