import re

pbxproj_path = '/Users/punjet/Documents/01_PROJECTS/ankiHelper/ankiHelper.xcodeproj/project.pbxproj'
with open(pbxproj_path, 'r') as f:
    content = f.read()

# We need to add CODE_SIGN_ENTITLEMENTS = "ankiHelper/ankiHelper.entitlements";
# in the buildSettings dictionary for both Debug and Release configurations of the main target.

# We will just replace ENABLE_APP_SANDBOX = YES; with 
# ENABLE_APP_SANDBOX = YES; CODE_SIGN_ENTITLEMENTS = "ankiHelper/ankiHelper.entitlements";

new_content = re.sub(
    r'(ENABLE_APP_SANDBOX\s*=\s*YES;)',
    r'\1\n\t\t\t\tCODE_SIGN_ENTITLEMENTS = "ankiHelper/ankiHelper.entitlements";',
    content
)

with open(pbxproj_path, 'w') as f:
    f.write(new_content)

print("Updated pbxproj")
