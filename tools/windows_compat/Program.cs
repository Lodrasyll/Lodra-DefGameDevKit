using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;

internal static class Program
{
    private static int Main(string[] args)
    {
        try
        {
            string executable = Process.GetCurrentProcess().MainModule?.FileName
                ?? Environment.GetCommandLineArgs()[0];
            string command = Path.GetFileNameWithoutExtension(executable).ToLowerInvariant();
            if (command == "cp")
            {
                CopyRecursive(args);
                return 0;
            }
            if (command == "zip")
            {
                CreateZip(args);
                return 0;
            }
            throw new InvalidOperationException("The shim must be invoked as cp.exe or zip.exe.");
        }
        catch (Exception error)
        {
            Console.Error.WriteLine(error.Message);
            return 1;
        }
    }

    private static void CopyRecursive(string[] args)
    {
        if (args.Length != 3 || args[0] != "-r")
        {
            throw new ArgumentException("Only 'cp -r <source> <destination>' is supported.");
        }

        string source = Path.GetFullPath(args[1]);
        string destinationRoot = Path.GetFullPath(args[2]);
        string sourceName = Path.GetFileName(source.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar));
        string destination = Directory.Exists(destinationRoot)
            ? Path.Combine(destinationRoot, sourceName)
            : destinationRoot;
        CopyDirectory(source, destination);
    }

    private static void CopyDirectory(string source, string destination)
    {
        Directory.CreateDirectory(destination);
        foreach (string file in Directory.GetFiles(source))
        {
            File.Copy(file, Path.Combine(destination, Path.GetFileName(file)), true);
        }
        foreach (string directory in Directory.GetDirectories(source))
        {
            CopyDirectory(directory, Path.Combine(destination, Path.GetFileName(directory)));
        }
    }

    private static void CreateZip(string[] args)
    {
        if (args.Length < 3 || args[0] != "-qr")
        {
            throw new ArgumentException("Only 'zip -qr <output> <inputs...>' is supported.");
        }

        string output = Path.GetFullPath(args[1]);
        if (File.Exists(output))
        {
            File.Delete(output);
        }
        using ZipArchive archive = ZipFile.Open(output, ZipArchiveMode.Create);
        for (int index = 2; index < args.Length; index++)
        {
            AddPath(archive, Path.GetFullPath(args[index]));
        }
    }

    private static void AddPath(ZipArchive archive, string input)
    {
        if (File.Exists(input))
        {
            archive.CreateEntryFromFile(input, Path.GetFileName(input), CompressionLevel.Optimal);
            return;
        }
        if (!Directory.Exists(input))
        {
            throw new DirectoryNotFoundException(input);
        }

        string rootName = Path.GetFileName(input.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar));
        foreach (string file in Directory.GetFiles(input, "*", SearchOption.AllDirectories))
        {
            string relative = Path.GetRelativePath(input, file).Replace('\\', '/');
            archive.CreateEntryFromFile(file, rootName + "/" + relative, CompressionLevel.Optimal);
        }
    }
}
