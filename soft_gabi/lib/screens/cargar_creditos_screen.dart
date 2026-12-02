import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/producto.dart';
import '../providers/cantina_scope.dart';
import '../theme.dart';
import '../utils/formato.dart';

/// La vendedora suma créditos a un alumno cuando los papás pagan en efectivo
/// (o corrige un saldo con un monto negativo). Lo hace el servidor.
class CargarCreditosScreen extends StatefulWidget {
  const CargarCreditosScreen({super.key});

  @override
  State<CargarCreditosScreen> createState() => _CargarCreditosScreenState();
}

class _CargarCreditosScreenState extends State<CargarCreditosScreen> {
  final _busqueda = TextEditingController();
  final _monto = TextEditingController();
  final _nota = TextEditingController();
  String? _elegidoUid;
  bool _guardando = false;
  bool _restar = false;

  @override
  void dispose() {
    _busqueda.dispose();
    _monto.dispose();
    _nota.dispose();
    super.dispose();
  }

  Future<void> _cargar(Usuario alumno) async {
    final valor = int.tryParse(_monto.text.trim());
    if (valor == null || valor <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Poné un monto')));
      return;
    }
    final monto = _restar ? -valor : valor;
    setState(() => _guardando = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final saldo = await CantinaScope.read(context).ajustarCreditos(alumno.uid, monto, _nota.text.trim());
      _monto.clear();
      _nota.clear();
      messenger.showSnackBar(SnackBar(
        content: Text('${monto > 0 ? 'Cargaste' : 'Descontaste'} ${pesos(valor)} a ${alumno.nombre}. '
            'Nuevo saldo: ${pesos(saldo)}'),
      ));
    } on StateError catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('No se pudo cargar. Probá de nuevo.')));
    }
    if (mounted) setState(() => _guardando = false);
  }

  @override
  Widget build(BuildContext context) {
    final cantina = CantinaScope.of(context);
    if (!cantina.puedeVerVentas) {
      return const Scaffold(body: Center(child: Text('🔒 Acceso exclusivo para la vendedora')));
    }
    final alumnos = cantina.usuariosRegistrados
        .where((u) => !u.esVendedora && !u.esMaster)
        .toList()
      ..sort((a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()));
    final q = _busqueda.text.trim().toLowerCase();
    final resultados = q.isEmpty
        ? const <Usuario>[]
        : alumnos
            .where((u) => u.nombre.toLowerCase().contains(q) || u.email.toLowerCase().contains(q))
            .take(8)
            .toList();
    final elegido = alumnos.where((u) => u.uid == _elegidoUid).firstOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('🪙 Cargar créditos')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Cuando los papás pagan en efectivo en la cantina, buscá al alumno y cargale el monto.',
              style: TextStyle(fontSize: 14, color: AppColors.gris)),
          const SizedBox(height: 12),
          TextField(
            controller: _busqueda,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Buscar alumno por nombre o email',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _busqueda.text.isEmpty
                  ? null
                  : IconButton(icon: const Icon(Icons.clear), onPressed: () => setState(_busqueda.clear)),
            ),
          ),
          if (q.isNotEmpty && resultados.isEmpty)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('No hay alumnos con ese nombre.', style: TextStyle(color: AppColors.gris)),
            ),
          for (final u in resultados)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              title: Text(u.nombre, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(u.email),
              trailing: Text(pesos(u.creditos),
                  style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.verde)),
              onTap: () => setState(() {
                _elegidoUid = u.uid;
                _busqueda.clear();
                FocusScope.of(context).unfocus();
              }),
            ),
          if (elegido != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(elegido.nombre,
                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                            Text(elegido.email, style: const TextStyle(color: AppColors.gris)),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text('SALDO',
                              style: TextStyle(
                                  fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.gris)),
                          Text(pesos(elegido.creditos),
                              style: const TextStyle(
                                  fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.verde)),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Cargar'), icon: Icon(Icons.add)),
                      ButtonSegment(value: true, label: Text('Descontar'), icon: Icon(Icons.remove)),
                    ],
                    selected: {_restar},
                    onSelectionChanged: (s) => setState(() => _restar = s.first),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _monto,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Monto', prefixText: '\$ '),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _nota,
                    maxLength: 120,
                    decoration: const InputDecoration(labelText: 'Nota (opcional)'),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: _restar ? AppColors.rojo : AppColors.verde),
                    onPressed: _guardando ? null : () => _cargar(elegido),
                    child: _guardando
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(_restar ? 'Descontar créditos' : 'Cargar créditos',
                            style: const TextStyle(fontSize: 16)),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
