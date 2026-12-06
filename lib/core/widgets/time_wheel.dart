import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Lembar pemilih jam gaya iOS (Apple HIG, "Pickers"): roda jam dan menit
/// 24 jam, dengan "Batal" di kiri dan "Selesai" (tebal) di kanan.
/// Mengembalikan menit sejak tengah malam, atau null kalau dibatalkan.
Future<int?> showYbTimeWheel(
  BuildContext context, {
  required String title,
  required int initialMinutes,
}) {
  // Roda menit berjarak 5; jam awal dibulatkan supaya cocok.
  final start = (initialMinutes ~/ 5) * 5;
  var picked = start;
  return showModalBottomSheet<int>(
    context: context,
    useRootNavigator: true,
    builder: (context) => SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 56,
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: NavigationToolbar(
              leading: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Batal'),
              ),
              middle: Text(
                title,
                style: YbText.body(size: 17, weight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: TextButton(
                onPressed: () => Navigator.pop(context, picked),
                style: TextButton.styleFrom(
                  textStyle: YbText.body(size: 17, weight: FontWeight.w700),
                ),
                child: const Text('Selesai'),
              ),
            ),
          ),
          SizedBox(
            height: 216,
            child: CupertinoDatePicker(
              mode: CupertinoDatePickerMode.time,
              use24hFormat: true,
              minuteInterval: 5,
              initialDateTime: DateTime(2000, 1, 1, start ~/ 60, start % 60),
              onDateTimeChanged: (d) => picked = d.hour * 60 + d.minute,
            ),
          ),
        ],
      ),
    ),
  );
}
