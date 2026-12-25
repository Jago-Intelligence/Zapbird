bool keyboardValueAllowed(String library, String name) =>
    library == 'package:flutter/src/services/text_input.dart' &&
    const {
      'TextInputType.numberWithOptions',
      'TextInputType.text*g',
      'TextInputType.multiline*g',
      'TextInputType.number*g',
      'TextInputType.phone*g',
      'TextInputType.datetime*g',
      'TextInputType.emailAddress*g',
      'TextInputType.url*g',
      'TextInputType.visiblePassword*g',
      'TextInputType.name*g',
      'TextInputType.streetAddress*g',
      'TextInputType.none*g',
      'TextInputType.webSearch*g',
      'TextInputType.twitter*g',
      'TextInputType.values*g',
      'TextInputAction.values*g',
    }.contains(name);
