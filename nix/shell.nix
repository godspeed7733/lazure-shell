{ runCommand, qt6 }:
runCommand "lazure-shell" { nativeBuildInputs = [ qt6.qtshadertools ]; } ''
  cp -r ${../shell} $out
  chmod -R u+w $out
  for f in $out/*.frag $out/*.vert; do
    qsb --qt6 -o "$f.qsb" "$f"
  done
''
