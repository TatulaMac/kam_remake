#!/usr/bin/env python3
"""Generates ios/KaMRemake.xcodeproj/project.pbxproj (hand written project, no xcodegen on this Mac).
Re-run after adding source files: python3 scripts/dev/gen_xcodeproj.py"""
import hashlib, os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
IOS = ROOT  # <repo>/ios

def oid(name):
    return hashlib.md5(name.encode()).hexdigest()[:24].upper()

sources = ['main.m', 'KaMGLView.m', 'KaMHost.m', 'KaMViewController.m', 'KaMPathCase.c']
headers = ['KaMEngine.h', 'KaMGLView.h', 'KaMHost.h', 'KaMViewController.h', 'KaMPathCase.h']
resources = ['Assets.xcassets', 'Settings.bundle']

LIBS = '-lkamcore -lgl4es -lbass -lvorbisfile -lvorbis -logg -lopenal -lc++ -liconv'
FRAMEWORKS = ' '.join('-framework ' + f for f in
    ['UIKit', 'Foundation', 'QuartzCore', 'OpenGLES', 'AudioToolbox', 'CoreAudio', 'AVFoundation'])
# FPC's packed FPC_THREADVARTABLES are not pointer aligned: ld-prime refuses them with chained fixups
LDFLAGS = f'{LIBS} {FRAMEWORKS} -Wl,-no_fixup_chains'

files = []  # (fileref id, name, type)
def ftype(n):
    return {'.m': 'sourcecode.c.objc', '.c': 'sourcecode.c.c', '.h': 'sourcecode.c.h', '.xcassets': 'folder.assetcatalog',
            '.plist': 'text.plist.xml', '.bundle': 'wrapper.plug-in', '.xcconfig': 'text.xcconfig'}[os.path.splitext(n)[1]]

o = []
w = o.append
w('// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {\n\t};\n\tobjectVersion = 77;\n\tobjects = {\n')

w('\n/* Begin PBXBuildFile section */\n')
for n in sources:
    w(f'\t\t{oid("bf"+n)} /* {n} in Sources */ = {{isa = PBXBuildFile; fileRef = {oid("fr"+n)} /* {n} */; }};\n')
for n in resources:
    w(f'\t\t{oid("bf"+n)} /* {n} in Resources */ = {{isa = PBXBuildFile; fileRef = {oid("fr"+n)} /* {n} */; }};\n')
w('/* End PBXBuildFile section */\n')

w('\n/* Begin PBXFileReference section */\n')
for n in sources + headers + resources + ['Info.plist']:
    w(f'\t\t{oid("fr"+n)} /* {n} */ = {{isa = PBXFileReference; lastKnownFileType = {ftype(n)}; path = {n}; sourceTree = "<group>"; }};\n')
# Team + bundle id: Signing.xcconfig (tracked) includes Local.xcconfig (yours, git-ignored)
w(f'\t\t{oid("frSigning")} /* Signing.xcconfig */ = {{isa = PBXFileReference; lastKnownFileType = text.xcconfig; path = Signing.xcconfig; sourceTree = "<group>"; }};\n')
w(f'\t\t{oid("product")} /* KaM Remake.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = "KaM Remake.app"; sourceTree = BUILT_PRODUCTS_DIR; }};\n')
w('/* End PBXFileReference section */\n')

w('\n/* Begin PBXFrameworksBuildPhase section */\n')
w(f'\t\t{oid("phase.fw")} /* Frameworks */ = {{\n\t\t\tisa = PBXFrameworksBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = (\n\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};\n')
w('/* End PBXFrameworksBuildPhase section */\n')

w('\n/* Begin PBXGroup section */\n')
w(f'\t\t{oid("group.main")} = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n\t\t\t\t{oid("group.src")} /* KaMRemake */,\n\t\t\t\t{oid("frSigning")} /* Signing.xcconfig */,\n\t\t\t\t{oid("group.products")} /* Products */,\n\t\t\t);\n\t\t\tsourceTree = "<group>";\n\t\t}};\n')
w(f'\t\t{oid("group.products")} /* Products */ = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n\t\t\t\t{oid("product")} /* KaM Remake.app */,\n\t\t\t);\n\t\t\tname = Products;\n\t\t\tsourceTree = "<group>";\n\t\t}};\n')
w(f'\t\t{oid("group.src")} /* KaMRemake */ = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n')
for n in sources + headers + resources + ['Info.plist']:
    w(f'\t\t\t\t{oid("fr"+n)} /* {n} */,\n')
w('\t\t\t);\n\t\t\tpath = KaMRemake;\n\t\t\tsourceTree = "<group>";\n\t\t};\n')
w('/* End PBXGroup section */\n')

w('\n/* Begin PBXNativeTarget section */\n')
w(f'''\t\t{oid("target")} /* KaMRemake */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {oid("cl.target")} /* Build configuration list for PBXNativeTarget "KaMRemake" */;
\t\t\tbuildPhases = (
\t\t\t\t{oid("phase.src")} /* Sources */,
\t\t\t\t{oid("phase.fw")} /* Frameworks */,
\t\t\t\t{oid("phase.res")} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = KaMRemake;
\t\t\tproductName = "KaM Remake";
\t\t\tproductReference = {oid("product")} /* KaM Remake.app */;
\t\t\tproductType = "com.apple.product-type.application";
\t\t}};
''')
w('/* End PBXNativeTarget section */\n')

w('\n/* Begin PBXProject section */\n')
w(f'''\t\t{oid("project")} /* Project object */ = {{
\t\t\tisa = PBXProject;
\t\t\tattributes = {{
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastUpgradeCheck = 2730;
\t\t\t\tTargetAttributes = {{
\t\t\t\t\t{oid("target")} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 27.3;
\t\t\t\t\t}};
\t\t\t\t}};
\t\t\t}};
\t\t\tbuildConfigurationList = {oid("cl.project")} /* Build configuration list for PBXProject "KaMRemake" */;
\t\t\tdevelopmentRegion = en;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
\t\t\t\ten,
\t\t\t\tBase,
\t\t\t);
\t\t\tmainGroup = {oid("group.main")};
\t\t\tproductRefGroup = {oid("group.products")} /* Products */;
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\t{oid("target")} /* KaMRemake */,
\t\t\t);
\t\t}};
''')
w('/* End PBXProject section */\n')

w('\n/* Begin PBXResourcesBuildPhase section */\n')
w(f'\t\t{oid("phase.res")} /* Resources */ = {{\n\t\t\tisa = PBXResourcesBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = (\n')
for n in resources:
    w(f'\t\t\t\t{oid("bf"+n)} /* {n} in Resources */,\n')
w('\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t};\n')
w('/* End PBXResourcesBuildPhase section */\n')

w('\n/* Begin PBXSourcesBuildPhase section */\n')
w(f'\t\t{oid("phase.src")} /* Sources */ = {{\n\t\t\tisa = PBXSourcesBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = (\n')
for n in sources:
    w(f'\t\t\t\t{oid("bf"+n)} /* {n} in Sources */,\n')
w('\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t};\n')
w('/* End PBXSourcesBuildPhase section */\n')

def settings(d):
    s = ''
    for k in sorted(d):
        v = d[k]
        if isinstance(v, list):
            s += f'\t\t\t\t{q(k)} = (\n' + ''.join(f'\t\t\t\t\t{q(x)},\n' for x in v) + '\t\t\t\t);\n'
        else:
            s += f"\t\t\t\t{q(k)} = {q(v)};\n"
    return s

def q(v):
    v = str(v)
    if v and all(c.isalnum() or c in '._/' for c in v):
        return v
    return '"' + v.replace('\\', '\\\\').replace('"', '\\"') + '"'

project_common = {
    'ALWAYS_SEARCH_USER_PATHS': 'NO',
    'CLANG_ENABLE_MODULES': 'YES',
    'CLANG_ENABLE_OBJC_ARC': 'YES',
    'CLANG_WARN_DOCUMENTATION_COMMENTS': 'NO',
    'GCC_C_LANGUAGE_STANDARD': 'gnu17',
    'IPHONEOS_DEPLOYMENT_TARGET': '26.0',
    'SDKROOT': 'iphoneos',
    'ENABLE_USER_SCRIPT_SANDBOXING': 'YES',
}
proj_debug = dict(project_common, DEBUG_INFORMATION_FORMAT='dwarf-with-dsym', GCC_OPTIMIZATION_LEVEL='0',
                  ONLY_ACTIVE_ARCH='YES', GCC_PREPROCESSOR_DEFINITIONS=['DEBUG=1', '$(inherited)'])
proj_release = dict(project_common, DEBUG_INFORMATION_FORMAT='dwarf-with-dsym', VALIDATE_PRODUCT='YES')

target_common = {
    'ASSETCATALOG_COMPILER_APPICON_NAME': 'AppIcon',
    'CODE_SIGN_STYLE': 'Automatic',
    'CURRENT_PROJECT_VERSION': '1',
    'MARKETING_VERSION': '1.0',
    'GENERATE_INFOPLIST_FILE': 'NO',
    'INFOPLIST_FILE': 'KaMRemake/Info.plist',
    'PRODUCT_BUNDLE_IDENTIFIER': '$(KAM_BUNDLE_ID)',
    'PRODUCT_NAME': 'KaM Remake',
    'TARGETED_DEVICE_FAMILY': '1,2',
    'SUPPORTED_PLATFORMS': 'iphoneos iphonesimulator',
    'SUPPORTS_MACCATALYST': 'NO',
    'SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD': 'NO',
    'ARCHS': 'arm64',
    'GCC_PREPROCESSOR_DEFINITIONS': ['GLES_SILENCE_DEPRECATION=1', '$(inherited)'],
    'HEADER_SEARCH_PATHS': ['"$(SRCROOT)/vendor/ios/device/include"'],
    'LIBRARY_SEARCH_PATHS[sdk=iphoneos*]': ['"$(SRCROOT)/build/ios/device"', '"$(SRCROOT)/vendor/ios/device/lib"'],
    'LIBRARY_SEARCH_PATHS[sdk=iphonesimulator*]': ['"$(SRCROOT)/build/ios/sim"', '"$(SRCROOT)/vendor/ios/sim/lib"'],
    'OTHER_LDFLAGS': LDFLAGS.split(' '),
    'DEAD_CODE_STRIPPING': 'YES',
}

def config(name, key, d, base=False):
    ref = f'\t\t\tbaseConfigurationReference = {oid("frSigning")} /* Signing.xcconfig */;\n' if base else ''
    return (f'\t\t{oid(key)} /* {name} */ = {{\n\t\t\tisa = XCBuildConfiguration;\n{ref}\t\t\tbuildSettings = {{\n'
            + settings(d) + f'\t\t\t}};\n\t\t\tname = {name};\n\t\t}};\n')

w('\n/* Begin XCBuildConfiguration section */\n')
w(config('Debug', 'cfg.project.debug', proj_debug))
w(config('Release', 'cfg.project.release', proj_release))
w(config('Debug', 'cfg.target.debug', target_common, True))
w(config('Release', 'cfg.target.release', target_common, True))
w('/* End XCBuildConfiguration section */\n')

w('\n/* Begin XCConfigurationList section */\n')
for key, label, dkey, rkey in [('cl.project', 'PBXProject "KaMRemake"', 'cfg.project.debug', 'cfg.project.release'),
                               ('cl.target', 'PBXNativeTarget "KaMRemake"', 'cfg.target.debug', 'cfg.target.release')]:
    w(f'\t\t{oid(key)} /* Build configuration list for {label} */ = {{\n\t\t\tisa = XCConfigurationList;\n\t\t\tbuildConfigurations = (\n\t\t\t\t{oid(dkey)} /* Debug */,\n\t\t\t\t{oid(rkey)} /* Release */,\n\t\t\t);\n\t\t\tdefaultConfigurationIsVisible = 0;\n\t\t\tdefaultConfigurationName = Release;\n\t\t}};\n')
w('/* End XCConfigurationList section */\n')

w(f'\t}};\n\trootObject = {oid("project")} /* Project object */;\n}}\n')

pdir = os.path.join(IOS, 'KaMRemake.xcodeproj')
os.makedirs(pdir, exist_ok=True)
open(os.path.join(pdir, 'project.pbxproj'), 'w').write(''.join(o))

# Shared scheme, so xcodebuild -scheme and a fresh Xcode window find it
sdir = os.path.join(pdir, 'xcshareddata', 'xcschemes')
os.makedirs(sdir, exist_ok=True)
ref = f'''<BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{oid("target")}" BuildableName = "KaM Remake.app" BlueprintName = "KaMRemake" ReferencedContainer = "container:KaMRemake.xcodeproj"></BuildableReference>'''
open(os.path.join(sdir, 'KaMRemake.xcscheme'), 'w').write(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "2730" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            {ref}
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv = "YES">
   </TestAction>
   <LaunchAction buildConfiguration = "Release" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "NO">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         {ref}
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration = "Release" shouldUseLaunchSchemeArgsEnv = "YES" savedToolIdentifier = "" useCustomWorkingDirectory = "NO" debugDocumentVersioning = "YES">
   </ProfileAction>
   <AnalyzeAction buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
''')
print('written', pdir)
