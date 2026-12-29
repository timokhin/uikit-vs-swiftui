#!/usr/bin/env python3
"""Dependency-free deterministic Xcode project generator (no network/cache)."""
import hashlib
from pathlib import Path
import json

root = Path(__file__).resolve().parent
proj = root / "Benchmark.xcodeproj"
schemes = proj / "xcshareddata/xcschemes"
schemes.mkdir(parents=True, exist_ok=True)
objects = {}
def key(s): return hashlib.sha256(s.encode()).hexdigest()[:24].upper()
class Ref(str): pass
def ref(s): return Ref(key(s))
def obj(label, **data):
    objects[key(label)] = data
    return ref(label)
def fmt(x, depth=0):
    tab = '\t' * depth
    if isinstance(x, Ref): return str(x)
    if isinstance(x, dict):
        return '{\n' + ''.join(tab+'\t'+k+' = '+fmt(v, depth+1)+';\n' for k,v in x.items()) + tab+'}'
    if isinstance(x, list):
        return '(\n' + ''.join(tab+'\t'+fmt(v, depth+1)+',\n' for v in x) + tab+')'
    return json.dumps(str(x), ensure_ascii=False)

def cfgs(name, settings):
    cfg = obj(name + '.release', isa='XCBuildConfiguration', buildSettings=settings, name='Release')
    return obj(name + '.cfglist', isa='XCConfigurationList', buildConfigurations=[cfg], defaultConfigurationIsVisible=0, defaultConfigurationName='Release')

def file(name, path, typ='sourcecode.swift', tree='SOURCE_ROOT'):
    return obj(name, isa='PBXFileReference', lastKnownFileType=typ, name=Path(path).name, path=path, sourceTree=tree)

def phases(name, files):
    builds = [obj(name + '.build.' + str(i), isa='PBXBuildFile', fileRef=f) for i, f in enumerate(files)]
    return [
        obj(name+'.sources', isa='PBXSourcesBuildPhase', buildActionMask=2147483647, files=builds, runOnlyForDeploymentPostprocessing=0),
        obj(name+'.frameworks', isa='PBXFrameworksBuildPhase', buildActionMask=2147483647, files=[], runOnlyForDeploymentPostprocessing=0),
        obj(name+'.resources', isa='PBXResourcesBuildPhase', buildActionMask=2147483647, files=[], runOnlyForDeploymentPostprocessing=0)
    ]

common = [file('fixture','Common/BenchFixture.swift'), file('entry','Common/App.swift')]
tests = file('tests','Tests/BenchmarkUITests.swift')
plist = file('plist','Common/Info.plist','text.plist.xml')
product_refs, targets, src_refs = [], [], common + [plist, tests]
target_attrs = {}
common_settings = dict(
    SDKROOT='iphoneos',
    IPHONEOS_DEPLOYMENT_TARGET='27.2',
    TARGETED_DEVICE_FAMILY='1',
    SUPPORTED_PLATFORMS='iphoneos iphonesimulator',
    CODE_SIGNING_ALLOWED='NO',
    CODE_SIGNING_REQUIRED='NO',
    SWIFT_VERSION='5.0',
    SWIFT_OPTIMIZATION_LEVEL='-O',
    SWIFT_COMPILATION_MODE='wholemodule',
    DEBUG_INFORMATION_FORMAT='dwarf-with-dsym',
    ONLY_ACTIVE_ARCH='YES',
    CLANG_ENABLE_MODULES='YES',
    ENABLE_TESTABILITY='NO',
)
project_cfg = cfgs('project',common_settings)
for variant in ('SwiftUI','UIKit'):
    app = variant + 'Benchmark'
    test = app + 'UITests'
    variant_ref = file(variant, '../'+variant+'/Variant.swift')
    src_refs.append(variant_ref)
    app_prod = file(app+'.product', app+'.app','wrapper.application','BUILT_PRODUCTS_DIR')
    test_prod = file(test+'.product', test+'.xctest','wrapper.cfbundle','BUILT_PRODUCTS_DIR')
    product_refs.extend([app_prod, test_prod])
    app_cfg = cfgs(app, dict(PRODUCT_NAME='$(TARGET_NAME)', PRODUCT_BUNDLE_IDENTIFIER='org.benchmark.roadmapui.v2.'+variant.lower(), INFOPLIST_FILE='Common/Info.plist', GENERATE_INFOPLIST_FILE='NO', LD_RUNPATH_SEARCH_PATHS='$(inherited) @executable_path/Frameworks'))
    app_target = obj(app, isa='PBXNativeTarget', buildConfigurationList=app_cfg, buildPhases=phases(app,common+[variant_ref]), buildRules=[], dependencies=[], name=app, productName=app, productReference=app_prod, productType='com.apple.product-type.application')
    proxy = obj(test+'.proxy', isa='PBXContainerItemProxy', containerPortal=ref('project'), proxyType=1, remoteGlobalIDString=app_target, remoteInfo=app)
    dep = obj(test+'.dep', isa='PBXTargetDependency', target=app_target, targetProxy=proxy)
    test_cfg = cfgs(test, dict(PRODUCT_NAME='$(TARGET_NAME)', PRODUCT_BUNDLE_IDENTIFIER='org.benchmark.roadmapui.v2.'+variant.lower()+'.uitests', GENERATE_INFOPLIST_FILE='YES', TEST_TARGET_NAME=app, LD_RUNPATH_SEARCH_PATHS='$(inherited) @executable_path/Frameworks @loader_path/Frameworks'))
    test_target = obj(test, isa='PBXNativeTarget', buildConfigurationList=test_cfg, buildPhases=phases(test,[tests]), buildRules=[], dependencies=[dep], name=test, productName=test, productReference=test_prod, productType='com.apple.product-type.bundle.ui-testing')
    targets.extend([app_target,test_target])
    target_attrs[str(app_target)] = dict(CreatedOnToolsVersion='27.2')
    target_attrs[str(test_target)] = dict(CreatedOnToolsVersion='27.2', TestTargetID=app_target)
    def buildref(target, name, ext):
        return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" BuildableName="{name}.{ext}" BlueprintName="{name}" ReferencedContainer="container:Benchmark.xcodeproj"/>'
    app_elem = buildref(app_target, app, 'app')
    test_elem = buildref(test_target, test, 'xctest')
    xml = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2720" version="1.7">
  <BuildAction parallelizeBuildables="NO" buildImplicitDependencies="YES">
    <BuildActionEntries>
      <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{app_elem}</BuildActionEntry>
      <BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="NO">{test_elem}</BuildActionEntry>
    </BuildActionEntries>
  </BuildAction>
  <TestAction buildConfiguration="Release" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES">
    <Testables><TestableReference skipped="NO" parallelizable="NO">{test_elem}</TestableReference></Testables>
  </TestAction>
  <LaunchAction buildConfiguration="Release" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" allowLocationSimulation="NO">
    <BuildableProductRunnable runnableDebuggingMode="0">{app_elem}</BuildableProductRunnable>
  </LaunchAction>
  <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES">
    <BuildableProductRunnable runnableDebuggingMode="0">{app_elem}</BuildableProductRunnable>
  </ProfileAction>
  <AnalyzeAction buildConfiguration="Release"/>
  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
"""
    (schemes/(app+'.xcscheme')).write_text(xml)

products = obj('products', isa='PBXGroup', children=product_refs, name='Products', sourceTree='<group>')
main = obj('main', isa='PBXGroup', children=src_refs+[products], sourceTree='<group>')
project = obj('project', isa='PBXProject', attributes=dict(BuildIndependentTargetsInParallel=0, LastUpgradeCheck=2720, TargetAttributes=target_attrs), buildConfigurationList=project_cfg, compatibilityVersion='Xcode 14.0', developmentRegion='en', hasScannedForEncodings=0, knownRegions=['en','Base'], mainGroup=main, productRefGroup=products, projectDirPath='', projectRoot='', targets=targets)
openstep = '// !$*UTF8*$!\n' + fmt(dict(archiveVersion=1, classes={}, objectVersion=56, objects=objects, rootObject=project))+'\n'
(proj/'project.pbxproj').write_text(openstep)
print(proj)
