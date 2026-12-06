package net.kdt.pojavlaunch;

import com.google.gson.Gson;
import java.io.ByteArrayInputStream;
import java.io.File;
import java.io.InputStream;
import java.lang.reflect.Constructor;
import java.net.JarURLConnection;
import java.net.URL;
import java.util.Arrays;
import java.util.Collections;
import java.util.List;
import net.kdt.pojavlaunch.value.DependentLibrary;

/**
 * Run on Java 8 with the two legacy Forge installer profiles installed in
 * POJAV_GAME_DIR and the bundled launcher.jar, lwjgl.jar and Gson on the
 * application classpath with PojavClassLoader as the system loader.
 * Arguments are the profile ID, Gson version, LaunchWrapper version and ASM version.
 */
public class LegacyForgeCompatibility {
    public static void main(String[] args) throws Exception {
        JMinecraftVersionList.Version profile = Tools.getVersionInfo(args[0]);
        List<String> paths = Arrays.asList(Tools.generateLibClasspath(profile));
        String gsonName = "gson-" + args[1] + ".jar";
        for (String jar : Arrays.asList(gsonName, "launchwrapper-" + args[2] + ".jar",
                "asm-all-" + args[3] + ".jar", "lzma-0.0.1.jar", "jinput-2.0.5.jar")) {
            if (paths.stream().noneMatch(p -> new File(p).getName().equals(jar))) {
                throw new AssertionError("Missing " + jar);
            }
        }
        if (paths.stream().anyMatch(p -> p.contains("/jinput-platform/"))) {
            throw new AssertionError("Classifier-only JInput entry on the Java classpath");
        }
        String mixed = "{\"name\":\"test:mixed:1\",\"natives\":{\"osx\":\"natives-osx\"}," +
            "\"downloads\":{\"artifact\":{\"path\":\"test/mixed.jar\"},\"classifiers\":{}}}";
        DependentLibrary lib = Tools.GLOBAL_GSON.fromJson(mixed, DependentLibrary.class);
        Tools.preProcessLibraries(new DependentLibrary[]{lib});
        if (lib._skip || !Tools.artifactToPath(lib).equals("test/mixed.jar")) {
            throw new AssertionError("Dropped Java artifact supplied alongside classifiers");
        }
        DependentLibrary oldJna = new DependentLibrary();
        oldJna.name = "net.java.dev.jna:jna:4.4.0";
        DependentLibrary newJna = new DependentLibrary();
        newJna.name = "net.java.dev.jna:jna:6.0";
        Tools.preProcessLibraries(new DependentLibrary[]{oldJna, newJna});
        if (!Tools.artifactToPath(oldJna).endsWith("/jna-5.13.0.jar") ||
                !Tools.artifactToPath(newJna).endsWith("/jna-6.0.jar")) {
            throw new AssertionError("Unexpected JNA selection");
        }
        PojavClassLoader loader = (PojavClassLoader) ClassLoader.getSystemClassLoader();
        Tools.configureGameClassLoader(loader, profile);
        Class<?> launch = loader.loadClass("net.minecraft.launchwrapper.Launch");
        Constructor<?> constructor = launch.getDeclaredConstructor();
        constructor.setAccessible(true);
        constructor.newInstance();
        ClassLoader forge = (ClassLoader) launch.getField("classLoader").get(null);
        for (String name : Arrays.asList("org.objectweb.asm.ClassReader", "LZMA.LzmaInputStream",
                "net.java.games.input.Controller", "org.lwjgl.opengl.Display")) {
            Class.forName(name, false, forge);
        }
        Class<?> gameGson = forge.loadClass("com.google.gson.Gson");
        URL source = gameGson.getProtectionDomain().getCodeSource().getLocation();
        URL jar = ((JarURLConnection) source.openConnection()).getJarFileURL();
        if (!new File(jar.toURI()).getName().equals(gsonName) || gameGson == Gson.class) {
            throw new AssertionError("Unexpected game Gson source: " + source);
        }
        if (!new File(Gson.class.getProtectionDomain().getCodeSource().getLocation().toURI())
                .getName().equals("gson-2.13.1.jar")) {
            throw new AssertionError("Launcher Gson changed");
        }
        if (args[2].equals("1.12")) {
            Class<?> metadata = forge.loadClass("cpw.mods.fml.common.MetadataCollection");
            String json = "[{\"modid\":\"fixture\",\"name\":\"Fixture mod\",\"version\":\"1\"}]";
            InputStream fixture = new ByteArrayInputStream(json.getBytes("UTF-8"));
            Object collection = metadata.getMethod("from", InputStream.class, String.class).invoke(null, fixture, "fixture");
            Object mod = metadata.getMethod("getMetadataForId", String.class, java.util.Map.class)
                .invoke(collection, "fixture", Collections.emptyMap());
            if (!"Fixture mod".equals(mod.getClass().getField("name").get(mod))) {
                throw new AssertionError("Forge could not read mod metadata");
            }
        }
        System.out.println("Verified " + args[0] + " and game Gson from " + source);
    }
}
