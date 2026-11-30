import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../ui/pma_ui.dart';

class FormSectionCard extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final IconData icon;

  const FormSectionCard({
    super.key,
    required this.title,
    required this.children,
    this.icon = Icons.fact_check_outlined,
  });

  @override
  Widget build(BuildContext context) {
    return PmaCard(
      color: Pma.card,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: Pma.canvas,
                foregroundColor: Pma.ink,
                child: Icon(icon),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Pma.ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

class FormDropdownField<T> extends StatelessWidget {
  final String label;
  final T? value;
  final List<T> items;
  final String Function(T) display;
  final void Function(T?) onChanged;
  final String? Function(T?)? validator;

  const FormDropdownField({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.display,
    required this.onChanged,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    final T? safeValue = (value != null && items.contains(value))
        ? value
        : null;
    return FormFieldLabel(
      label: label,
      child: DropdownButtonFormField<T>(
        initialValue: safeValue,
        decoration: const InputDecoration(),
        items: items
            .map((i) => DropdownMenuItem(value: i, child: Text(display(i))))
            .toList(),
        onChanged: onChanged,
        validator: validator,
        isExpanded: true,
      ),
    );
  }
}

class FormDateField extends StatelessWidget {
  final String label;
  final DateTime? date;
  final VoidCallback onTap;
  final String? hint;

  const FormDateField({
    super.key,
    required this.label,
    required this.date,
    required this.onTap,
    this.hint,
  });

  @override
  Widget build(BuildContext context) {
    return FormFieldLabel(
      label: label,
      child: InkWell(
        onTap: onTap,
        child: InputDecorator(
          decoration: const InputDecoration(
            suffixIcon: Icon(Icons.calendar_today, size: 18),
          ),
          child: Text(
            date != null
                ? DateFormat('dd/MM/yyyy').format(date!)
                : (hint ?? 'Select'),
            style: TextStyle(
              fontSize: 14,
              color: date == null ? Pma.inkSoft : null,
            ),
          ),
        ),
      ),
    );
  }
}

class FormWeightField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final FocusNode? focusNode;
  final FocusNode? nextFocus;
  final ValueChanged<String>? onChanged;
  final Color? statusColor;

  const FormWeightField({
    super.key,
    required this.controller,
    required this.label,
    this.focusNode,
    this.nextFocus,
    this.onChanged,
    this.statusColor,
  });

  @override
  Widget build(BuildContext context) {
    final border = statusColor != null
        ? OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: statusColor!, width: 1.8),
          )
        : OutlineInputBorder(borderRadius: BorderRadius.circular(16));

    return FormFieldLabel(
      label: label,
      child: TextFormField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
        textInputAction: nextFocus != null
            ? TextInputAction.next
            : TextInputAction.done,
        onFieldSubmitted: (_) => nextFocus?.requestFocus(),
        style: TextStyle(
          color: Pma.ink,
          fontWeight: statusColor != null ? FontWeight.w600 : null,
        ),
        decoration: InputDecoration(
          suffixText: 'g',
          border: border,
          enabledBorder: border,
          focusedBorder: statusColor != null
              ? border.copyWith(
                  borderSide: BorderSide(color: statusColor!, width: 2.2),
                )
              : null,
        ),
        onChanged: onChanged,
      ),
    );
  }
}

class FormInfoItem extends StatelessWidget {
  final String label;
  final String value;

  const FormInfoItem({super.key, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: Pma.inkSoft)),
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ],
    );
  }
}

class FormStatusChoice extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const FormStatusChoice({
    super.key,
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      shape: const StadiumBorder(),
      side: BorderSide(color: selected ? color : AppColors.divider),
      selectedColor: color.withValues(alpha: 0.15),
      backgroundColor: Pma.card,
      checkmarkColor: Pma.ink,
      label: Text(
        label,
        style: const TextStyle(color: Pma.ink, fontWeight: FontWeight.w600),
      ),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

class FormFieldLabel extends StatelessWidget {
  const FormFieldLabel({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Text(
            label,
            style: const TextStyle(color: Pma.ink, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    ),
  );
}
