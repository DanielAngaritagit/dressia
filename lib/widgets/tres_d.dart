import 'package:flutter/material.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

import '../servicios/repositorio.dart';

/// Cuota gratuita de ZeroGPU de Hugging Face para una cuenta gratis (compartida por toda la app).
const cuotaGpuSegundos = 300.0;

/// Segundos aproximados que consume una generación (medidos: 15–40 s).
const gpuPorGeneracion = 30.0;

/// Avisa a los medidores que hubo una generación nueva y deben recargarse.
final cambiosGpu = ValueNotifier<int>(0);

/// Modelo 3D (GLB) guardado en el bucket privado: se gira con el dedo o el mouse y se acerca con pellizco/rueda.
class Visor3D extends StatefulWidget {
  Visor3D(this.ruta, {Key? key, required this.descripcion}) : super(key: key ?? ValueKey('3d:$ruta'));
  final String ruta;
  final String descripcion;

  @override
  State<Visor3D> createState() => _Visor3DState();
}

class _Visor3DState extends State<Visor3D> {
  late final Future<String> _url = Repositorio.instancia.urlFoto(widget.ruta);

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [esquema.surfaceContainerLow, esquema.surfaceContainerHighest],
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: FutureBuilder<String>(
          future: _url,
          builder: (context, s) {
            if (s.hasError) {
              return Center(child: Text('No se pudo cargar el modelo 3D.', style: TextStyle(color: esquema.error)));
            }
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            return Stack(children: [
              Positioned.fill(
                child: ModelViewer(
                  src: s.data!,
                  alt: widget.descripcion,
                  ar: false,
                  autoRotate: true,
                  autoRotateDelay: 1500,
                  cameraControls: true,
                  disablePan: true,
                  shadowIntensity: 1,
                  exposure: 1.1,
                  backgroundColor: Colors.transparent,
                  debugLogging: false,
                ),
              ),
              Positioned(
                left: 8,
                bottom: 8,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: esquema.surface.withValues(alpha: .85), borderRadius: BorderRadius.circular(20)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.threesixty, size: 16, color: esquema.primary),
                        const SizedBox(width: 6),
                        Text('Arrastra para girar', style: Theme.of(context).textTheme.labelSmall),
                      ]),
                    ),
                  ),
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

/// Barra con la cuota gratuita de GPU usada en las últimas 24 h (por toda la app).
class MedidorGpu extends StatefulWidget {
  const MedidorGpu({super.key});

  @override
  State<MedidorGpu> createState() => _MedidorGpuState();
}

class _MedidorGpuState extends State<MedidorGpu> {
  late Future<double> _usada = Repositorio.instancia.gpuUsada();

  void _recargar() => setState(() => _usada = Repositorio.instancia.gpuUsada());

  @override
  void initState() {
    super.initState();
    cambiosGpu.addListener(_recargar);
  }

  @override
  void dispose() {
    cambiosGpu.removeListener(_recargar);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return FutureBuilder<double>(
      future: _usada,
      builder: (context, s) {
        final usada = (s.data ?? 0).clamp(0, cuotaGpuSegundos).toDouble();
        final restantes = ((cuotaGpuSegundos - usada) / gpuPorGeneracion).floor();
        final fraccion = usada / cuotaGpuSegundos;
        final color = fraccion > .85 ? t.colorScheme.error : (fraccion > .6 ? t.colorScheme.tertiary : t.colorScheme.primary);
        return Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(Icons.bolt, size: 18, color: color),
                const SizedBox(width: 6),
                Expanded(child: Text('GPU gratis de hoy', style: t.textTheme.titleSmall)),
                Text(
                  !s.hasData ? '…' : (restantes > 0 ? '≈ $restantes ${restantes == 1 ? 'generación' : 'generaciones'}' : 'Agotada'),
                  style: t.textTheme.labelLarge?.copyWith(color: color),
                ),
              ]),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: s.hasData ? fraccion : null,
                  minHeight: 8,
                  color: color,
                  backgroundColor: t.colorScheme.surfaceContainerHighest,
                  semanticsLabel: 'Cuota de GPU usada',
                  semanticsValue: '${(fraccion * 100).round()} %',
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Compartida por todos los usuarios de la app · se renueva 24 h después del primer uso · valores aproximados.',
                style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
            ]),
          ),
        );
      },
    );
  }
}

/// Panel de "generando…" con tiempo transcurrido, para esperas de 15 s a 1 min.
class Generando extends StatelessWidget {
  const Generando({super.key, required this.texto});
  final String texto;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 14),
          Text(texto, textAlign: TextAlign.center, style: t.textTheme.bodyMedium),
          const SizedBox(height: 4),
          StreamBuilder<int>(
            stream: Stream.periodic(const Duration(seconds: 1), (i) => i + 1),
            builder: (context, s) => Text(
              '${s.data ?? 0} s · puede tardar hasta 1 min',
              style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ),
        ]),
      ),
    );
  }
}
