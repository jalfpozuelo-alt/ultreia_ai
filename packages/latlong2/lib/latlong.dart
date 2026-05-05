library latlong2;

import 'dart:math' as math;

// Funciones de conversión que pide el error
double radianToDeg(double radian) => radian * (180.0 / math.pi);
double degToRadian(double degree) => degree * (math.pi / 180.0);

class LatLng {
  final double latitude;
  final double longitude;

  const LatLng(this.latitude, this.longitude);

  double get lat => latitude;
  double get lng => longitude;

  // ESTOS SON LOS GETTERS QUE TE PIDE EL ERROR EN ROJO
  double get latitudeInRad => latitude * (math.pi / 180.0);
  double get longitudeInRad => longitude * (math.pi / 180.0);

  @override
  String toString() => 'LatLng(lat: $latitude, lng: $longitude)';

  @override
  bool operator ==(Object other) =>
      other is LatLng &&
      other.latitude == latitude &&
      other.longitude == longitude;

  @override
  int get hashCode => latitude.hashCode ^ longitude.hashCode;
}

class Distance {
  const Distance();
  double destination(LatLng seed, double distance, double bearing) => 0.0;
  LatLng offset(LatLng origin, double distance, double bearing) => origin;
}
