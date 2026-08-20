import re
import sys

pbxproj_path = "/Users/punjet/Documents/01_PROJECTS/ankiHelper/ankiHelper.xcodeproj/project.pbxproj"

with open(pbxproj_path, 'r') as f:
    content = f.read()

# Remove the PBXBuildFile entry
content = re.sub(r'\s*[0-9A-F]+ /\* Info\.plist in Sources \*/ = \{isa = PBXBuildFile; fileRef = [0-9A-F]+ /\* Info\.plist \*/; \};\n', '', content)

# Remove from PBXSourcesBuildPhase
content = re.sub(r'\s*[0-9A-F]+ /\* Info\.plist in Sources \*/,\n', '', content)

# Remove the PBXFileReference entry
content = re.sub(r'\s*[0-9A-F]+ /\* Info\.plist \*/ = \{isa = PBXFileReference; lastKnownFileType = sourcecode\.swift; path = Info\.plist; sourceTree = "<group>"; \};\n', '', content)

# Remove from PBXGroup (children list)
content = re.sub(r'\s*[0-9A-F]+ /\* Info\.plist \*/,\n', '', content)

# Remove from PBXFileSystemSynchronizedBuildFileExceptionSet
content = re.sub(r'\s*Info\.plist,\n', '', content)

with open(pbxproj_path, 'w') as f:
    f.write(content)

print("pbxproj updated")
