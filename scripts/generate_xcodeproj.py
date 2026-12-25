#!/usr/bin/env python3
"""Generate ObecnoEmployee.xcodeproj (no external deps)."""

from __future__ import annotations

import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "ObecnoEmployee"
TESTS = ROOT / "ObecnoEmployeeTests"
PROJ = ROOT / "ObecnoEmployee.xcodeproj"


def nid() -> str:
    return uuid.uuid4().hex[:24].upper()


def main() -> None:
    app_swift = sorted(p for p in APP.rglob("*.swift") if p.is_file())
    test_swift = sorted(p for p in TESTS.rglob("*.swift") if p.is_file()) if TESTS.exists() else []
    privacy = APP / "Resources" / "PrivacyInfo.xcprivacy"
    info = APP / "Resources" / "Info.plist"
    assets = APP / "Resources" / "Assets.xcassets"

    ids = {
        "project": nid(),
        "root": nid(),
        "appGroup": nid(),
        "testGroup": nid(),
        "products": nid(),
        "appTarget": nid(),
        "testTarget": nid(),
        "appProduct": nid(),
        "testProduct": nid(),
        "sources": nid(),
        "resources": nid(),
        "frameworks": nid(),
        "testSources": nid(),
        "testProxy": nid(),
        "testDep": nid(),
        "projConfigs": nid(),
        "appConfigs": nid(),
        "testConfigs": nid(),
        "debugProj": nid(),
        "releaseProj": nid(),
        "debugApp": nid(),
        "releaseApp": nid(),
        "debugTest": nid(),
        "releaseTest": nid(),
        "assetsRef": nid(),
        "assetsBuild": nid(),
        "privacyRef": nid(),
        "privacyBuild": nid(),
        "infoRef": nid(),
    }

    file_ref: dict[Path, str] = {p: nid() for p in app_swift + test_swift}
    build_ref: dict[Path, str] = {p: nid() for p in app_swift + test_swift}

    o: list[str] = []
    w = o.append
    w("// !$*UTF8*$!")
    w("{")
    w("\tarchiveVersion = 1;")
    w("\tclasses = {};")
    w("\tobjectVersion = 56;")
    w("\tobjects = {")

    # PBXBuildFile
    for p in app_swift:
        w(f"\t\t{build_ref[p]} = {{isa = PBXBuildFile; fileRef = {file_ref[p]}; }};")
    for p in test_swift:
        w(f"\t\t{build_ref[p]} = {{isa = PBXBuildFile; fileRef = {file_ref[p]}; }};")
    w(f"\t\t{ids['assetsBuild']} = {{isa = PBXBuildFile; fileRef = {ids['assetsRef']}; }};")
    w(f"\t\t{ids['privacyBuild']} = {{isa = PBXBuildFile; fileRef = {ids['privacyRef']}; }};")

    # PBXFileReference
    for p in app_swift:
        rel = p.relative_to(APP).as_posix()
        w(
            f'\t\t{file_ref[p]} = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{rel}"; sourceTree = "<group>"; }};'
        )
    for p in test_swift:
        w(
            f'\t\t{file_ref[p]} = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{p.name}"; sourceTree = "<group>"; }};'
        )
    w(
        f'\t\t{ids["appProduct"]} = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = ObecnoEmployee.app; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )
    w(
        f'\t\t{ids["testProduct"]} = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = ObecnoEmployeeTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )
    w(
        f'\t\t{ids["assetsRef"]} = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; name = Assets.xcassets; path = Resources/Assets.xcassets; sourceTree = "<group>"; }};'
    )
    w(
        f'\t\t{ids["privacyRef"]} = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; name = PrivacyInfo.xcprivacy; path = Resources/PrivacyInfo.xcprivacy; sourceTree = "<group>"; }};'
    )
    w(
        f'\t\t{ids["infoRef"]} = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; name = Info.plist; path = Resources/Info.plist; sourceTree = "<group>"; }};'
    )

    # Groups
    w(f"\t\t{ids['appGroup']} = {{")
    w("\t\t\tisa = PBXGroup;")
    w("\t\t\tchildren = (")
    for p in app_swift:
        w(f"\t\t\t\t{file_ref[p]},")
    w(f"\t\t\t\t{ids['assetsRef']},")
    w(f"\t\t\t\t{ids['privacyRef']},")
    w(f"\t\t\t\t{ids['infoRef']},")
    w("\t\t\t);")
    w('\t\t\tpath = ObecnoEmployee;')
    w('\t\t\tsourceTree = "<group>";')
    w("\t\t};")

    w(f"\t\t{ids['testGroup']} = {{")
    w("\t\t\tisa = PBXGroup;")
    w("\t\t\tchildren = (")
    for p in test_swift:
        w(f"\t\t\t\t{file_ref[p]},")
    w("\t\t\t);")
    w('\t\t\tpath = ObecnoEmployeeTests;')
    w('\t\t\tsourceTree = "<group>";')
    w("\t\t};")

    w(f"\t\t{ids['products']} = {{")
    w("\t\t\tisa = PBXGroup;")
    w(f"\t\t\tchildren = ({ids['appProduct']}, {ids['testProduct']});")
    w('\t\t\tname = Products;')
    w('\t\t\tsourceTree = "<group>";')
    w("\t\t};")

    w(f"\t\t{ids['root']} = {{")
    w("\t\t\tisa = PBXGroup;")
    w(f"\t\t\tchildren = ({ids['appGroup']}, {ids['testGroup']}, {ids['products']});")
    w('\t\t\tsourceTree = "<group>";')
    w("\t\t};")

    # Build phases
    w(f"\t\t{ids['sources']} = {{")
    w("\t\t\tisa = PBXSourcesBuildPhase;")
    w("\t\t\tbuildActionMask = 2147483647;")
    w("\t\t\tfiles = (")
    for p in app_swift:
        w(f"\t\t\t\t{build_ref[p]},")
    w("\t\t\t);")
    w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    w("\t\t};")

    w(f"\t\t{ids['resources']} = {{")
    w("\t\t\tisa = PBXResourcesBuildPhase;")
    w("\t\t\tbuildActionMask = 2147483647;")
    w(f"\t\t\tfiles = ({ids['assetsBuild']}, {ids['privacyBuild']});")
    w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    w("\t\t};")

    w(f"\t\t{ids['frameworks']} = {{")
    w("\t\t\tisa = PBXFrameworksBuildPhase;")
    w("\t\t\tbuildActionMask = 2147483647;")
    w("\t\t\tfiles = ();")
    w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    w("\t\t};")

    w(f"\t\t{ids['testSources']} = {{")
    w("\t\t\tisa = PBXSourcesBuildPhase;")
    w("\t\t\tbuildActionMask = 2147483647;")
    w("\t\t\tfiles = (")
    for p in test_swift:
        w(f"\t\t\t\t{build_ref[p]},")
    w("\t\t\t);")
    w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    w("\t\t};")

    # Targets
    w(f"\t\t{ids['appTarget']} = {{")
    w("\t\t\tisa = PBXNativeTarget;")
    w(f"\t\t\tbuildConfigurationList = {ids['appConfigs']};")
    w(f"\t\t\tbuildPhases = ({ids['sources']}, {ids['frameworks']}, {ids['resources']});")
    w("\t\t\tbuildRules = ();")
    w("\t\t\tdependencies = ();")
    w('\t\t\tname = ObecnoEmployee;')
    w('\t\t\tproductName = ObecnoEmployee;')
    w(f"\t\t\tproductReference = {ids['appProduct']};")
    w('\t\t\tproductType = "com.apple.product-type.application";')
    w("\t\t};")

    w(f"\t\t{ids['testProxy']} = {{")
    w("\t\t\tisa = PBXContainerItemProxy;")
    w(f"\t\t\tcontainerPortal = {ids['project']};")
    w("\t\t\tproxyType = 1;")
    w(f"\t\t\tremoteGlobalIDString = {ids['appTarget']};")
    w('\t\t\tremoteInfo = ObecnoEmployee;')
    w("\t\t};")
    w(f"\t\t{ids['testDep']} = {{")
    w("\t\t\tisa = PBXTargetDependency;")
    w(f"\t\t\ttarget = {ids['appTarget']};")
    w(f"\t\t\ttargetProxy = {ids['testProxy']};")
    w("\t\t};")

    w(f"\t\t{ids['testTarget']} = {{")
    w("\t\t\tisa = PBXNativeTarget;")
    w(f"\t\t\tbuildConfigurationList = {ids['testConfigs']};")
    w(f"\t\t\tbuildPhases = ({ids['testSources']});")
    w("\t\t\tbuildRules = ();")
    w(f"\t\t\tdependencies = ({ids['testDep']});")
    w('\t\t\tname = ObecnoEmployeeTests;')
    w('\t\t\tproductName = ObecnoEmployeeTests;')
    w(f"\t\t\tproductReference = {ids['testProduct']};")
    w('\t\t\tproductType = "com.apple.product-type.bundle.unit-test";')
    w("\t\t};")

    w(f"\t\t{ids['project']} = {{")
    w("\t\t\tisa = PBXProject;")
    w("\t\t\tattributes = {LastUpgradeCheck = 1600;};")
    w(f"\t\t\tbuildConfigurationList = {ids['projConfigs']};")
    w('\t\t\tcompatibilityVersion = "Xcode 15.0";')
    w("\t\t\tdevelopmentRegion = en;")
    w("\t\t\thasScannedForEncodings = 0;")
    w("\t\t\tknownRegions = (en, Base);")
    w(f"\t\t\tmainGroup = {ids['root']};")
    w(f"\t\t\tproductRefGroup = {ids['products']};")
    w('\t\t\tprojectDirPath = "";')
    w('\t\t\tprojectRoot = "";')
    w(f"\t\t\ttargets = ({ids['appTarget']}, {ids['testTarget']});")
    w("\t\t};")

    def cfg(cid: str, name: str, body: str) -> None:
        w(f"\t\t{cid} = {{")
        w("\t\t\tisa = XCBuildConfiguration;")
        w("\t\t\tbuildSettings = {")
        for line in body.strip("\n").splitlines():
            w(line)
        w("\t\t\t};")
        w(f"\t\t\tname = {name};")
        w("\t\t};")

    cfg(
        ids["debugProj"],
        "Debug",
        """
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = dwarf;
				GCC_DYNAMIC_NO_PIC = NO;
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				ONLY_ACTIVE_ARCH = YES;
				SDKROOT = iphoneos;
				SWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";
				SWIFT_OPTIMIZATION_LEVEL = "-Onone";
				SWIFT_VERSION = 5.0;
""",
    )
    cfg(
        ids["releaseProj"],
        "Release",
        """
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				COPY_PHASE_STRIP = NO;
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				SDKROOT = iphoneos;
				SWIFT_COMPILATION_MODE = wholemodule;
				SWIFT_VERSION = 5.0;
""",
    )
    app_body = """
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				CODE_SIGNING_ALLOWED = YES;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				ENABLE_PREVIEWS = YES;
				ENABLE_TESTABILITY = YES;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = ObecnoEmployee/Resources/Info.plist;
				LD_RUNPATH_SEARCH_PATHS = ("$(inherited)", "@executable_path/Frameworks");
				MARKETING_VERSION = 1.1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.obecno.app;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
				SWIFT_EMIT_LOC_STRINGS = YES;
				TARGETED_DEVICE_FAMILY = 1;
"""
    cfg(ids["debugApp"], "Debug", app_body)
    cfg(ids["releaseApp"], "Release", app_body)
    test_body = """
				BUNDLE_LOADER = "$(TEST_HOST)";
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.obecno.app.tests;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_VERSION = 5.0;
				TARGETED_DEVICE_FAMILY = 1;
				TEST_HOST = "$(BUILT_PRODUCTS_DIR)/ObecnoEmployee.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/ObecnoEmployee";
"""
    cfg(ids["debugTest"], "Debug", test_body)
    cfg(ids["releaseTest"], "Release", test_body)

    def clist(cid: str, a: str, b: str) -> None:
        w(f"\t\t{cid} = {{")
        w("\t\t\tisa = XCConfigurationList;")
        w(f"\t\t\tbuildConfigurations = ({a}, {b});")
        w("\t\t\tdefaultConfigurationIsVisible = 0;")
        w("\t\t\tdefaultConfigurationName = Release;")
        w("\t\t};")

    clist(ids["projConfigs"], ids["debugProj"], ids["releaseProj"])
    clist(ids["appConfigs"], ids["debugApp"], ids["releaseApp"])
    clist(ids["testConfigs"], ids["debugTest"], ids["releaseTest"])

    w("\t};")
    w(f"\trootObject = {ids['project']};")
    w("}")

    PROJ.mkdir(parents=True, exist_ok=True)
    (PROJ / "project.pbxproj").write_text("\n".join(o) + "\n")
    ws = PROJ / "project.xcworkspace"
    ws.mkdir(exist_ok=True)
    (ws / "contents.xcworkspacedata").write_text(
        """<?xml version="1.0" encoding="UTF-8"?>
<Workspace version = "1.0">
   <FileRef location = "self:"></FileRef>
</Workspace>
"""
    )
    print(f"Generated {PROJ} with {len(app_swift)} app sources and {len(test_swift)} tests")


if __name__ == "__main__":
    main()
