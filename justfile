set shell := ["bash", "-euo", "pipefail", "-c"]

adhoc := "CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="

default:
    @just --list

build:
    xcodebuild -scheme Yutori -project Yutori.xcodeproj -configuration Debug -destination 'platform=macOS' build {{adhoc}}

test:
    xcodebuild -scheme Yutori -project Yutori.xcodeproj -configuration Debug -destination 'platform=macOS' -skip-testing:YutoriUITests test {{adhoc}}

test-ui:
    xcodebuild -scheme Yutori -project Yutori.xcodeproj -configuration Debug -destination 'platform=macOS' -only-testing:YutoriUITests test {{adhoc}}

test-core:
    swift test --package-path Packages/YutoriCore

test-scripts:
    shellcheck -x scripts/*.sh scripts/lib/*.sh scripts/tests/*.sh
    scripts/tests/run.sh

format:
    xcrun swift-format format --in-place --parallel --recursive Yutori YutoriTests YutoriUITests Packages/YutoriCore/Sources Packages/YutoriCore/Tests Packages/YutoriCore/Package.swift scripts
    swiftlint lint --fix

lint:
    xcrun swift-format lint --strict --parallel --recursive Yutori YutoriTests YutoriUITests Packages/YutoriCore/Sources Packages/YutoriCore/Tests Packages/YutoriCore/Package.swift scripts
    swiftlint lint --strict

clean:
    xcodebuild -scheme Yutori -project Yutori.xcodeproj clean
    rm -rf build/

version:
    scripts/release.sh version

bump version:
    scripts/release.sh bump {{version}}

release-check version:
    scripts/release.sh check {{version}}

notes version:
    scripts/release.sh notes {{version}}

dmg:
    scripts/create_dmg.sh

ship version:
    scripts/release.sh check {{version}}
    just lint
    just test-core
    just test
    scripts/ship.sh {{version}}

nuke:
    rm -rf build/
    rm -rf DerivedData/
    rm -rf ~/Library/Application\ Support/Yutori
    @echo "System data cleared."
