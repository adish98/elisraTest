import hudson.model.User
import jenkins.security.ApiTokenProperty
import jenkins.model.Jenkins
import java.nio.file.Files
import java.nio.file.attribute.PosixFilePermissions

def home = Jenkins.get().rootDir.toPath()
def target = home.resolve('.elisra-cli-auth')
if (!Files.exists(target)) {
    def admin = User.getById('admin', true)
    def property = admin.getProperty(ApiTokenProperty)
    def result = property.tokenStore.generateNewToken('elisra-local-cli')
    admin.save()
    def mode = PosixFilePermissions.asFileAttribute(PosixFilePermissions.fromString('rw-------'))
    def temp = Files.createTempFile(home, '.cli-', '.tmp', mode)
    Files.writeString(temp, 'admin:' + result.plainValue)
    Files.move(temp, target, java.nio.file.StandardCopyOption.ATOMIC_MOVE)
}
