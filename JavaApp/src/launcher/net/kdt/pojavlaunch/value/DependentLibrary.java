package net.kdt.pojavlaunch.value;

import java.util.Map;

public class DependentLibrary {
    public boolean _skip; // internal
    //public ArgRules[] rules;
    public String name;
    public LibraryDownloads downloads;
    public String url;
    public Map<String, String> natives;
    
    public static class LibraryDownloads {
        public MinecraftLibraryArtifact artifact;
        public Map<String, MinecraftLibraryArtifact> classifiers;
        public LibraryDownloads(MinecraftLibraryArtifact artifact) {
            this.artifact = artifact;
        }
    }
}

