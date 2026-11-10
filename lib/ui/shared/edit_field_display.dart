import 'package:flutter/material.dart';
import '../../core/card_utils.dart';

/// storeEditRequests өрістерін UI-да көрсету көмекшілері (pending + diff экрандары).

IconData editFieldIcon(String field) {
  switch (field) {
    case 'storeName':
      return Icons.store_outlined;
    case 'city':
      return Icons.location_on_outlined;
    case 'description':
      return Icons.notes_rounded;
    case 'ownerName':
      return Icons.person_outline_rounded;
    case 'ownerIin':
      return Icons.credit_card_outlined;
    case 'phone':
      return Icons.phone_outlined;
    case 'paymentCardNumber':
      return Icons.account_balance_wallet_outlined;
    case 'logoUrl':
      return Icons.image_outlined;
    default:
      return Icons.edit_outlined;
  }
}

/// Карта номерін топтап көрсетеді; қалғаны өзгеріссіз.
String editFieldDisplay(String field, String value) {
  if (value.isEmpty) return '—';
  if (field == 'paymentCardNumber') return formatCardDisplay(value);
  return value;
}

/// Өріс мәнін көрсетеді: логотип — кішкентай сурет, қалғаны — мәтін.
class EditFieldValue extends StatelessWidget {
  final String field;
  final String value;
  final TextStyle style;
  final int? maxLines;
  final double imageSize;
  const EditFieldValue({
    super.key,
    required this.field,
    required this.value,
    required this.style,
    this.maxLines,
    this.imageSize = 56,
  });

  @override
  Widget build(BuildContext context) {
    if (field == 'logoUrl' && value.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(imageSize * 0.22),
        child: Image.network(
          value,
          width: imageSize,
          height: imageSize,
          fit: BoxFit.cover,
          cacheWidth: (imageSize * 3).round(),
          errorBuilder: (_, __, ___) => SizedBox(
            width: imageSize,
            height: imageSize,
            child: const Icon(Icons.broken_image_outlined),
          ),
        ),
      );
    }
    return Text(editFieldDisplay(field, value),
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        style: style);
  }
}
