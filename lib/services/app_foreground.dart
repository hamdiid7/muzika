/*
 *     Copyright (C) 2026 Valeri Gokadze
 *
 *     Muzika is free software: you can redistribute it and/or modify
 *     it under the terms of the GNU General Public License as published by
 *     the Free Software Foundation, either version 3 of the License, or
 *     (at your option) any later version.
 *
 *     Muzika is distributed in the hope that it will be useful,
 *     but WITHOUT ANY WARRANTY; without even the implied warranty of
 *     MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 *     GNU General Public License for more details.
 *
 *     You should have received a copy of the GNU General Public License
 *     along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'package:material_ui/material_ui.dart';

/// Whether Muzika is on screen: false while the phone is locked or another
/// app is in front. Every video stops then (the Canvas, Clips, stories, the
/// artist's story): Android takes away the surface videos draw into, and a
/// video still decoding into it can take the whole app down. The song
/// itself plays on.
final appInForeground = ValueNotifier<bool>(true);

/// Called from the app's lifecycle: [AppLifecycleState.inactive] (the
/// notification shade pulled down, a dialog) keeps videos going; locking
/// passes through hidden and paused.
void updateAppForeground(AppLifecycleState state) {
  switch (state) {
    case AppLifecycleState.resumed:
      appInForeground.value = true;
    case AppLifecycleState.hidden:
    case AppLifecycleState.paused:
    case AppLifecycleState.detached:
      appInForeground.value = false;
    case AppLifecycleState.inactive:
      break;
  }
}
