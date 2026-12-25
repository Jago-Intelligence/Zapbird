enum Appearance {
  light,
  dark;

  Appearance get toggled => this == light ? dark : light;
}
