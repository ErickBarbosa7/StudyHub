import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_icons.dart';
import '../../core/theme.dart';
import '../../data/models/room_model.dart';
import '../../data/services/auth_service.dart';
import '../../logic/auth_provider.dart';
import '../../logic/room_provider.dart';
import 'custom_snackbar.dart';

const int _kMaxOwnedRooms = 10;

/// "Mis salas" (spec 001, Fase C): solo con cuenta. Entrar con un toque y,
/// en las propias, borrar.
class MyRoomsSection extends ConsumerStatefulWidget {
  const MyRoomsSection({super.key, required this.onJoin});

  /// Entra a la sala con ese código (la pantalla pone el nombre del usuario).
  final Future<void> Function(String roomCode) onJoin;

  @override
  ConsumerState<MyRoomsSection> createState() => _MyRoomsSectionState();
}

class _MyRoomsSectionState extends ConsumerState<MyRoomsSection> {
  List<MyRoom>? _rooms;
  bool _loading = false;
  String? _error;
  String? _loadedFor;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rooms = await ref.read(apiServiceProvider).listMyRooms();
      if (mounted) setState(() => _rooms = rooms);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudieron cargar tus salas.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _delete(MyRoom item) async {
    final c = context.colors;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: c.surface,
        title: Text('¿Borrar "${item.room.name}"?', style: TextStyle(color: c.ink)),
        content: Text(
          'Se borran la sala, sus tareas y su chat para todos. No se puede deshacer.',
          style: TextStyle(color: c.muted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: c.error, foregroundColor: c.onAccent),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(apiServiceProvider).deleteRoom(item.room.roomId);
      if (!mounted) return;
      showCustomNotification(context, title: 'Sala borrada', icon: AppIcons.trash2);
      await _load();
    } catch (e) {
      if (!mounted) return;
      showCustomNotification(
        context,
        title: e.toString().replaceFirst('Exception: ', ''),
        icon: AppIcons.circleAlert,
        iconColor: context.colors.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AuthUser? user = ref.watch(authProvider);
    if (user == null || !user.isAccount) {
      _loadedFor = null;
      _rooms = null;
      return const SizedBox.shrink();
    }
    // Carga al iniciar sesión y al cambiar de cuenta.
    if (_loadedFor != user.id) {
      _loadedFor = user.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }

    final c = context.colors;
    final rooms = _rooms ?? const <MyRoom>[];
    final owned = rooms.where((r) => r.isOwner && r.room.persistent).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 32),
        Row(
          children: [
            Icon(AppIcons.house, size: 18, color: c.study),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Mis salas',
                style: TextStyle(color: c.ink, fontSize: 17, fontWeight: AppType.weightBold),
              ),
            ),
            Text(
              '$owned/$_kMaxOwnedRooms propias',
              style: TextStyle(color: c.muted, fontSize: AppType.sizeCaption),
            ),
            IconButton(
              tooltip: 'Actualizar',
              onPressed: _loading ? null : _load,
              icon: Icon(AppIcons.refreshCw, size: 16, color: c.muted),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_loading && _rooms == null)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
            ),
          )
        else if (_error != null)
          Text(_error!, style: TextStyle(color: c.error, fontSize: AppType.sizeLabel))
        else if (rooms.isEmpty)
          Text(
            'Aún no tienes salas. Las que crees o a las que te unas aparecerán aquí.',
            style: TextStyle(color: c.muted, fontSize: AppType.sizeLabel),
          )
        else
          for (final item in rooms)
            _RoomTile(
              item: item,
              onTap: () => widget.onJoin(item.room.roomId),
              onDelete: item.isOwner ? () => _delete(item) : null,
            ),
      ],
    );
  }
}

class _RoomTile extends StatelessWidget {
  const _RoomTile({required this.item, required this.onTap, this.onDelete});

  final MyRoom item;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final subtitle = [
      item.room.roomId,
      item.isOwner ? 'Tuya' : 'De ${item.ownerName ?? 'otra persona'}',
      if (!item.room.persistent) 'Temporal',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: c.bg,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.room.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.ink, fontWeight: AppType.weightSemiBold),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.muted, fontSize: AppType.sizeCaption),
                      ),
                    ],
                  ),
                ),
                if (onDelete != null)
                  IconButton(
                    tooltip: 'Borrar sala',
                    onPressed: onDelete,
                    icon: Icon(AppIcons.trash2, size: 18, color: c.muted),
                  ),
                Icon(AppIcons.chevronRight, size: 18, color: c.muted),
                const SizedBox(width: 6),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
