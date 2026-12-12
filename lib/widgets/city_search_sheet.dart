import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/weather_service.dart';
import 'scroll_activity.dart';

/// Bottom sheet to pick the live-weather city.
///
/// Search any Pakistani city by name (Open-Meteo Geocoding API, free,
/// no key), use the device location, or fall back to the default city
/// Kharian. The sheet never leaves the screen half-open: results are
/// capped in height and the whole sheet scrolls with the keyboard.
class CitySearchSheet extends StatefulWidget {
  const CitySearchSheet({
    super.key,
    required this.service,
    required this.onCitySelected,
    required this.onUseMyLocation,
    required this.onUseDefault,
  });

  final WeatherService service;
  final ValueChanged<CityResult> onCitySelected;
  final VoidCallback onUseMyLocation;
  final VoidCallback onUseDefault;

  @override
  State<CitySearchSheet> createState() => _CitySearchSheetState();
}

class _CitySearchSheetState extends State<CitySearchSheet> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  String _query = '';
  List<CityResult> _results = <CityResult>[];
  bool _searching = false;
  String? _searchError;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String query) {
    _debounce?.cancel();
    setState(() {
      _query = query.trim();
      _results = <CityResult>[];
      _searchError = null;
      _searching = _query.isNotEmpty;
    });
    if (_query.isEmpty) return;
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      try {
        final List<CityResult> results = await widget.service.searchCities(
          _query,
        );
        if (!mounted) return;
        setState(() {
          _results = results;
          _searching = false;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _results = <CityResult>[];
          _searching = false;
          _searchError = 'Search failed — check your connection.';
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final Size screenSize = MediaQuery.sizeOf(context);
    final double keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final double usableHeight = (screenSize.height - keyboardInset).clamp(
      0.0,
      screenSize.height,
    );
    final double maxHeight = usableHeight * 0.92 < screenSize.height * 0.88
        ? usableHeight * 0.92
        : screenSize.height * 0.88;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          decoration: const BoxDecoration(
            color: Color(0xFF1E1B3A),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Choose your city',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _controller,
                    onChanged: _onQueryChanged,
                    textInputAction: TextInputAction.search,
                    cursorColor: Colors.white,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Search a Pakistani city…',
                      hintStyle: TextStyle(
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                      prefixIcon: const Icon(
                        Icons.search,
                        color: Colors.white70,
                      ),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_query.isEmpty) ...[
                    _SheetRow(
                      icon: Icons.my_location,
                      label: 'Use my location',
                      onTap: () {
                        Navigator.of(context).pop();
                        widget.onUseMyLocation();
                      },
                    ),
                    _SheetRow(
                      icon: Icons.location_city,
                      label: 'Kharian, Punjab (default)',
                      onTap: () {
                        Navigator.of(context).pop();
                        widget.onUseDefault();
                      },
                    ),
                  ] else if (_searching) ...[
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      ),
                    ),
                  ] else if (_searchError != null) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        _searchError!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ),
                  ] else if (_results.isEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'No Pakistani city found for "$_query".',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ),
                  ] else ...[
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280),
                      child: ListView.builder(
                        physics: kLightScrollPhysics,
                        shrinkWrap: true,
                        itemCount: _results.length,
                        itemBuilder: (context, index) {
                          final CityResult city = _results[index];
                          return _SheetRow(
                            icon: Icons.place_outlined,
                            label: city.display,
                            onTap: () {
                              Navigator.of(context).pop();
                              widget.onCitySelected(city);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetRow extends StatelessWidget {
  const _SheetRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, color: Colors.white70, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 15),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
