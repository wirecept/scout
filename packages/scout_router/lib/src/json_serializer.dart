import 'dart:convert';

import 'models/route_info.dart';

class RouteMapJsonSerializer {
  String serialize(List<RouteInfo> routes) {
    final data = {
      'generated': true,
      'routes': routes.map(_routeToMap).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  Map<String, dynamic> _routeToMap(RouteInfo r) {
    final map = <String, dynamic>{
      'path': r.fullPath,
      'access': r.access,
    };

    if (r.name != null) map['name'] = r.name;
    if (r.pathParams.isNotEmpty) map['pathParams'] = r.pathParams;
    if (r.queryParams.isNotEmpty) map['queryParams'] = r.queryParams;

    if (r.guards.isNotEmpty) map['guards'] = r.guards;

    if (r.extraTypeName != null) {
      map['extra'] = r.extraFields.isEmpty
          ? r.extraTypeName
          : {
              'type': r.extraTypeName,
              'fields': r.extraFields
                  .map((f) =>
                      {'name': f.name, 'type': f.type, 'required': f.required})
                  .toList(),
            };
    }

    if (r.children.isNotEmpty) {
      map['children'] = r.children.map(_routeToMap).toList();
    }

    return map;
  }
}
