# The model: `--model <file>`

`affected-tests --help model` prints this: the formats of the file `--model` reads. Through the plugin, `swift package affected-tests --help model` prints the same. A test keeps this copy equal to what the tool prints.

```text
THE MODEL: --model <file>

--model reads the package from a file instead of running swift package describe, which builds
the package's manifest. The file holds either format below; when it holds neither, the error
says what each one found wrong. Its paths are absolute: make it from this checkout, at this
path.

THE OUTPUT OF swift package describe --type json
  swift package describe --type json > model.json

  The tool reads its "path", each target's "name", "c99name", "type", "path", "sources" and
  "target_dependencies", and each product's "type" and "targets", which tell the dynamic
  libraries.

THE TOOL'S OWN MODEL, AS THE PLUGIN WRITES IT
  {
    "root": "/repo/pkg",
    "targets": [
      {
        "name": "Core",
        "moduleName": "Core",
        "kind": "library",
        "directory": "/repo/pkg/Sources/Core",
        "sources": ["/repo/pkg/Sources/Core/Core.swift"],
        "dependencies": [],
        "isInDynamicLibrary": false
      }
    ]
  }

  root                 The package's root.
  targets              Every target of the package.
  name                 The target's name, as Package.swift writes it.
  moduleName           Its module's name, as an import and a test's identifier spell it.
  kind                 library, executable, test, macro, plugin, snippet or other.
  directory            The target's directory.
  sources              The target's source files.
  dependencies         The names of the package's targets it depends on.
  isInDynamicLibrary   True when a dynamic library product of the package holds the target,
                       which a test may load from the build folder. May be left out: false.
```
