# The model: `--model <file>`

`affected-tests --help model` prints this: the formats of the file `--model` reads. Through the plugin, `swift package affected-tests --help model` prints the same. A test keeps this copy equal to what the tool prints.

What the model means, the units and their targets, and how the selection uses
them, is in [project.md](project.md).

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
  libraries. It describes the package alone: the packages it depends on by path, which the
  tool otherwise reads as well, are left out. Its "product_dependencies" name a product
  without its package, so a changed pin of Package.resolved runs the subgraph of every
  target that uses another package's product with this model, as without the plugin.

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
        "isInDynamicLibrary": false,
        "packageProducts": [
          { "name": "Algorithms", "package": "swift-algorithms", "reaches": ["swift-numerics"] }
        ]
      }
    ],
    "units": [
      {
        "kind": "package",
        "name": "Shared",
        "directory": "/repo/Shared",
        "targets": [ … ]
      }
    ],
    "pluginsUnlisted": true
  }

  root                 The package's root.
  targets              Every target of the package.
  name                 The target's name, as Package.swift writes it.
  moduleName           Its module's name, as an import and a test's identifier spell it.
  kind                 library, executable, test, macro, plugin, snippet or other.
  directory            The target's directory.
  sources              The target's source files.
  dependencies         The names of the targets it depends on: in its own package, and the
                       targets of the products it uses from a unit.
  isInDynamicLibrary   True when a dynamic library product of the package holds the target,
                       which a test may load from the build folder. May be left out: false.
  packageProducts      The products it uses of packages fetched from a URL or a registry:
                       each one's "name", the identity of its "package", which
                       Package.resolved names its pin by, and the identities of the packages
                       that package depends on, directly or not, in "reaches". A changed pin
                       selects the targets that it reaches. Without a package or "reaches",
                       it may reach every target that uses another package's product, whose
                       subgraph then runs. May be left out: none.
  units                The packages the package depends on by path, directly or not, each
                       once: a change there is followed into the package's tests. Each has
                       its "kind", package, its "name" and "directory", and its "targets",
                       without its test targets. May be left out: none.
  pluginsUnlisted      True when the model lists neither the packages' plugin targets nor the
                       targets' uses of them, as SwiftPM's context gives the plugin neither. A
                       change to an executable, or to a file in a package's Plugins folder,
                       then runs every test target whole, with a warning; --read-manifests
                       reads them with swift package dump-package. May be left out: false.
```
