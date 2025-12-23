import 'package:flutter_dotenv/flutter_dotenv.dart';

class Secrets {
  // ignore: non_constant_identifier_names
  static final API_BASE_URL = dotenv.get("API_BASE_URL", fallback: "");
  // ignore: non_constant_identifier_names
  static final APP_ENV = dotenv.get('APP_ENV', fallback: "");
}
