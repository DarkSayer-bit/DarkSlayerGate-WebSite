#!/usr/bin/env python3
"""Génère Vigie.xcodeproj sans XcodeGen (même réglages que project.yml)."""
import hashlib, os, sys

ROOT = sys.argv[1]
def uid(*parts):
    return hashlib.md5("|".join(parts).encode()).hexdigest()[:24].upper()

def files(d, ext):
    out=[]
    for dp, dn, fn in os.walk(os.path.join(ROOT, d)):
        dn.sort()
        for f in sorted(fn):
            if f.endswith(ext): out.append(os.path.relpath(os.path.join(dp, f), ROOT))
    return sorted(out)

shared = files("Shared", ".swift")
app_src = files("Vigie", ".swift")
ext_src = files("VigieFilter", ".swift")
extra = ["Vigie/Info.plist", "Vigie/Vigie.entitlements", "VigieFilter/Info.plist",
         "VigieFilter/VigieFilter.entitlements", "project.yml", "README.md"]

objs = {}  # id -> text
def add(i, body): objs[i] = body

def q(s):
    if s and all(c.isalnum() or c in "._/" for c in s) and not s[0].isdigit() or s in ("",):
        return s if s else '""'
    return '"' + s.replace('\\','\\\\').replace('"','\\"') + '"'

def ftype(p):
    return {".swift":"sourcecode.swift",".plist":"text.plist.xml",".entitlements":"text.plist.entitlements",
            ".yml":"text.yaml",".md":"net.daringfireball.markdown"}[os.path.splitext(p)[1]]

# Arborescence des groupes
tree = {}
for p in sorted(set(shared+app_src+ext_src+extra)):
    node = tree
    parts = p.split("/")
    for part in parts[:-1]:
        node = node.setdefault(part, {})
    node[parts[-1]] = None

fileref = {}
def build_group(name, node, path):
    gid = uid("group", path)
    children=[]
    for k in sorted(node, key=lambda k:(node[k] is None, k)):
        sub = path + "/" + k if path else k
        if node[k] is None:
            fid = uid("file", sub); fileref[sub]=fid
            add(fid, f'{{isa = PBXFileReference; lastKnownFileType = {ftype(sub)}; path = {q(k)}; sourceTree = "<group>"; }};')
            children.append(fid)
        else:
            children.append(build_group(k, node[k], sub))
    if path == "":
        return gid, children
    add(gid, '{isa = PBXGroup; children = (' + "".join(c+", " for c in children) + f'); path = {q(name)}; sourceTree = "<group>"; }};')
    return gid

main_gid, main_children = build_group("", tree, "")
products_gid = uid("group","Products")
app_prod = uid("product","app"); ext_prod = uid("product","ext")
add(app_prod, '{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Vigie.app; sourceTree = BUILT_PRODUCTS_DIR; };')
add(ext_prod, '{isa = PBXFileReference; explicitFileType = "wrapper.system-extension"; includeInIndex = 0; path = com.vigie.app.filter.systemextension; sourceTree = BUILT_PRODUCTS_DIR; };')
add(products_gid, f'{{isa = PBXGroup; children = ({app_prod}, {ext_prod}, ); name = Products; sourceTree = "<group>"; }};')
add(main_gid, '{isa = PBXGroup; children = (' + "".join(c+", " for c in main_children) + products_gid + ', ); sourceTree = "<group>"; };')

def sources_phase(target, srcs):
    pid = uid("sources", target); bfs=[]
    for s in srcs:
        b = uid("bf", target, s); bfs.append(b)
        add(b, f'{{isa = PBXBuildFile; fileRef = {fileref[s]}; }};')
    add(pid, '{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (' + "".join(b+", " for b in bfs) + '); runOnlyForDeploymentPostprocessing = 0; };')
    return pid

def fw_phase(target):
    pid = uid("frameworks", target)
    add(pid, '{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; };')
    return pid

def res_phase(target):
    pid = uid("resources", target)
    add(pid, '{isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; };')
    return pid

common = {
    "SWIFT_VERSION":"5.0","MARKETING_VERSION":"0.1.0","CURRENT_PROJECT_VERSION":"1",
    "MACOSX_DEPLOYMENT_TARGET":"14.0","SDKROOT":"macosx","CODE_SIGN_STYLE":"Manual",
    "CODE_SIGN_IDENTITY":"-","DEVELOPMENT_TEAM":"","PROVISIONING_PROFILE_SPECIFIER":"",
    "ENABLE_HARDENED_RUNTIME":"NO","GENERATE_INFOPLIST_FILE":"NO",
    "VIGIE_APP_GROUP":"VIGIEDEV00.com.vigie","VIGIE_MACH_SERVICE":"VIGIEDEV00.com.vigie.filter.xpc",
    "VIGIE_APP_BUNDLE_ID":"com.vigie.app","VIGIE_FILTER_BUNDLE_ID":"com.vigie.app.filter",
    "ALWAYS_SEARCH_USER_PATHS":"NO","CLANG_ENABLE_MODULES":"YES","ENABLE_STRICT_OBJC_MSGSEND":"YES",
    "COPY_PHASE_STRIP":"NO","GCC_C_LANGUAGE_STANDARD":"gnu11",
}
debug = {"DEBUG_INFORMATION_FORMAT":"dwarf","ONLY_ACTIVE_ARCH":"YES","ENABLE_TESTABILITY":"YES",
         "SWIFT_OPTIMIZATION_LEVEL":"-Onone","SWIFT_ACTIVE_COMPILATION_CONDITIONS":"DEBUG",
         "GCC_OPTIMIZATION_LEVEL":"0","GCC_PREPROCESSOR_DEFINITIONS":'("DEBUG=1", "$(inherited)")'}
release = {"DEBUG_INFORMATION_FORMAT":"dwarf-with-dsym","SWIFT_OPTIMIZATION_LEVEL":"-O",
           "SWIFT_COMPILATION_MODE":"wholemodule","ENABLE_NS_ASSERTIONS":"NO"}

def cfg(name, settings, key):
    cid = uid("cfg", key, name)
    body = "".join(f'{q(k)} = {v if v.startswith("(") else q(v)}; ' for k,v in sorted(settings.items()))
    add(cid, f'{{isa = XCBuildConfiguration; buildSettings = {{{body}}}; name = {name}; }};')
    return cid

def cfglist(key, d, r):
    lid = uid("cfglist", key)
    add(lid, f'{{isa = XCConfigurationList; buildConfigurations = ({cfg("Debug", d, key)}, {cfg("Release", r, key)}, ); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; }};')
    return lid

proj_list = cfglist("project", {**common, **debug}, {**common, **release})

app_settings = {"PRODUCT_NAME":"Vigie","PRODUCT_BUNDLE_IDENTIFIER":"$(VIGIE_APP_BUNDLE_ID)",
    "INFOPLIST_FILE":"Vigie/Info.plist","CODE_SIGN_ENTITLEMENTS":"Vigie/Vigie.entitlements",
    "LD_RUNPATH_SEARCH_PATHS":'("$(inherited)", "@executable_path/../Frameworks")',"COMBINE_HIDPI_IMAGES":"YES"}
ext_settings = {"PRODUCT_NAME":"$(VIGIE_FILTER_BUNDLE_ID)","PRODUCT_MODULE_NAME":"VigieFilter",
    "PRODUCT_BUNDLE_IDENTIFIER":"$(VIGIE_FILTER_BUNDLE_ID)","INFOPLIST_FILE":"VigieFilter/Info.plist",
    "CODE_SIGN_ENTITLEMENTS":"VigieFilter/VigieFilter.entitlements","SKIP_INSTALL":"YES",
    "LD_RUNPATH_SEARCH_PATHS":'("$(inherited)", "@executable_path/../Frameworks", "@executable_path/../../../../Frameworks")'}
app_list = cfglist("app", app_settings, app_settings)
ext_list = cfglist("ext", ext_settings, ext_settings)

app_t = uid("target","app"); ext_t = uid("target","ext"); proj = uid("project")

# Extension
add(ext_t, f'{{isa = PBXNativeTarget; buildConfigurationList = {ext_list}; buildPhases = ({sources_phase("ext", shared+ext_src)}, {fw_phase("ext")}, {res_phase("ext")}, ); buildRules = (); dependencies = (); name = VigieFilter; productName = VigieFilter; productReference = {ext_prod}; productType = "com.apple.product-type.system-extension"; }};')

# Embarquement de l'extension dans l'app
embed_bf = uid("bf","embed")
add(embed_bf, f'{{isa = PBXBuildFile; fileRef = {ext_prod}; settings = {{ATTRIBUTES = (CodeSignOnCopy, RemoveHeadersOnCopy, ); }}; }};')
embed = uid("embedphase")
add(embed, f'{{isa = PBXCopyFilesBuildPhase; buildActionMask = 2147483647; dstPath = "$(SYSTEM_EXTENSIONS_FOLDER_PATH)"; dstSubfolderSpec = 16; files = ({embed_bf}, ); name = "Embed System Extensions"; runOnlyForDeploymentPostprocessing = 0; }};')
proxy = uid("proxy"); dep = uid("dep")
add(proxy, f'{{isa = PBXContainerItemProxy; containerPortal = {proj}; proxyType = 1; remoteGlobalIDString = {ext_t}; remoteInfo = VigieFilter; }};')
add(dep, f'{{isa = PBXTargetDependency; target = {ext_t}; targetProxy = {proxy}; }};')

add(app_t, f'{{isa = PBXNativeTarget; buildConfigurationList = {app_list}; buildPhases = ({sources_phase("app", shared+app_src)}, {fw_phase("app")}, {res_phase("app")}, {embed}, ); buildRules = (); dependencies = ({dep}, ); name = Vigie; productName = Vigie; productReference = {app_prod}; productType = "com.apple.product-type.application"; }};')

add(proj, f'{{isa = PBXProject; attributes = {{BuildIndependentTargetsInParallel = YES; LastSwiftUpdateCheck = 1500; LastUpgradeCheck = 1500; }}; buildConfigurationList = {proj_list}; compatibilityVersion = "Xcode 14.0"; developmentRegion = fr; hasScannedForEncodings = 0; knownRegions = (fr, en, Base, ); mainGroup = {main_gid}; productRefGroup = {products_gid}; projectDirPath = ""; projectRoot = ""; targets = ({app_t}, {ext_t}, ); }};')

out = ["// !$*UTF8*$!", "{", "\tarchiveVersion = 1;", "\tclasses = {", "\t};", "\tobjectVersion = 56;", "\tobjects = {"]
for k in sorted(objs):
    out.append(f"\t\t{k} = {objs[k]}")
out += ["\t};", f"\trootObject = {proj};", "}", ""]

pdir = os.path.join(ROOT, "Vigie.xcodeproj")
os.makedirs(os.path.join(pdir, "xcshareddata", "xcschemes"), exist_ok=True)
open(os.path.join(pdir, "project.pbxproj"), "w").write("\n".join(out))

ref = lambda t, name, prod: f'''<BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{t}" BuildableName = "{prod}" BlueprintName = "{name}" ReferencedContainer = "container:Vigie.xcodeproj"></BuildableReference>'''
scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "1500" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            {ref(app_t, "Vigie", "Vigie.app")}
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         {ref(app_t, "Vigie", "Vigie.app")}
      </BuildableProductRunnable>
   </LaunchAction>
   <ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES"></ArchiveAction>
</Scheme>
'''
open(os.path.join(pdir, "xcshareddata", "xcschemes", "Vigie.xcscheme"), "w").write(scheme)
print("ok", len(objs), "objets")
