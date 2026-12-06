import java.io.File;
import java.lang.reflect.Method;
import java.util.Arrays;
import net.kdt.pojavlaunch.PojavClassLoader;
import net.kdt.pojavlaunch.Tools;
import net.kdt.pojavlaunch.value.DependentLibrary;
import net.kdt.pojavlaunch.JMinecraftVersionList;

/**
 * Run with the packaged patchjna agent, PojavClassLoader as the system loader,
 * launcher.jar and its Gson dependency on the application classpath. Pass a
 * version, its installed Mojang text2speech jar and the game's logging jars.
 * POJAV_GAME_DIR must point to the game directory containing libraries/.
 */
public class NarratorCompatibility {
    public static void main(String[] args) throws Exception {
        String os = System.getProperty("os.name");
        DependentLibrary lib = new DependentLibrary();
        lib.name = "com.mojang:text2speech:" + args[0];
        JMinecraftVersionList.Version version = new JMinecraftVersionList.Version();
        version.libraries = new DependentLibrary[] { lib };
        String[] paths = Tools.generateLibClasspath(version);
        File expectedJar = new File(args[1]).getCanonicalFile();
        if (paths.length != 1 || !new File(paths[0]).getCanonicalFile().equals(expectedJar)) {
            throw new AssertionError("Unexpected game classpath: " + Arrays.toString(paths));
        }
        PojavClassLoader loader = (PojavClassLoader) ClassLoader.getSystemClassLoader();
        for (int i = 1; i < args.length; i++) loader.addURL(new File(args[i]).toURI().toURL());
        Class<?> api = loader.loadClass("com.mojang.text2speech.Narrator");
        File source = new File(api.getProtectionDomain().getCodeSource().getLocation().toURI());
        if (!source.getCanonicalFile().equals(expectedJar)) throw new AssertionError("Shadowed by " + source);
        Object narrator = api.getMethod("getNarrator").invoke(null);
        if ((boolean) api.getMethod("active").invoke(narrator)) throw new AssertionError("Desktop backend selected");
        for (Method method : api.getMethods()) {
            if (method.getName().equals("say")) {
                Object[] values = {"Test", false, 1.0f};
                method.invoke(narrator, Arrays.copyOf(values, method.getParameterCount()));
            }
        }
        api.getMethod("clear").invoke(narrator);
        if (args[0].equals("1.17.9") || args[0].equals("1.18.11")) {
            Class<?> platform = loader.loadClass("com.mojang.text2speech.OperatingSystem");
            if (!platform.getMethod("get").invoke(null).equals(platform.getField("UNSUPPORTED").get(null))) {
                throw new AssertionError("iOS identified as a desktop OS");
            }
            loader.loadClass("com.mojang.text2speech.Narrator$InitializeException");
            if (api.getField("EMPTY").get(null) != narrator) throw new AssertionError("Expected EMPTY");
        }
        if (!os.equals(System.getProperty("os.name"))) throw new AssertionError("Changed global os.name");
        System.out.println("Verified Mojang narrator " + args[0] + " with os.name=" + os);
    }
}
