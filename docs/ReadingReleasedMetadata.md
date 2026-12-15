# Reading released metadata from the Knowledge Graph

This guide shows how to read released openMINDS metadata from the production EBRAINS Knowledge Graph (KG) with `kglist` and `kgpull`. The [Getting Started](GettingStarted.md) tutorial covers writing to your own space on the pre-production server.

## Select the openMINDS version

The KG holds openMINDS v4 metadata. The toolbox converts KG instances with the openMINDS model version given by the `KgOpenMINDSVersion` preference (default 4), and `kglist`, `kgpull` and `kgsave` raise `OMKG:checkEnvironment:OpenMindsVersionMismatch` when another version is active. Select the version before the first call, with no openMINDS instances in memory, because MATLAB does not reload class definitions while instances of them exist:

```matlab
openminds.version(omkg.getpref("KgOpenMINDSVersion"))
```

## Choose the server

The `DefaultServer` preference is `PREPROD`, the pre-production KG. Released metadata is on the production server, `PROD`. Pass it per call with the `Server` option:

```matlab
datasetVersions = kglist("DatasetVersion", space="dataset", Server="PROD");
```

or set it as the default:

```matlab
omkg.setpref("DefaultServer", "PROD")
```

`omkg.setpref` saves the preferences to `fullfile(prefdir, "OMKGToolboxPreferences.mat")`, so the server stays `PROD` in every later session of the same MATLAB release until you set it back with `omkg.setpref("DefaultServer", "PREPROD")`. Run `omkg.getpref()` to see the current preferences.

## Choose the space

`kglist` lists one KG space, given by its `space` option. The default is the `DefaultSpace` preference, `myspace` in the tutorial, which holds only your own instances. Released instances are in shared spaces:

| Space | Holds, for example |
|---|---|
| `dataset` | `DatasetVersion`, `Dataset`, `FileRepository`, `Subject`, `TissueSample` |
| `common` | `Person`, `Organization`, `Funding` |
| `controlled` | controlled terms, such as `Species` and `Technique` (the default space of the `controlledTerms` module) |

`space="auto"` looks the space up for the listed type in `src/omkg/resources/defaults/default_spaces.json` with `omkg.util.resolveSpace`:

```matlab
people = kglist("Person", space="auto", Server="PROD");
```

`kglist` lists the `RELEASED` stage by default. `kgpull` returns the released copy of an instance, or its draft if the instance has not been released (`Stage=["RELEASED", "IN_PROGRESS"]`).

## Page through a type

`kglist` returns one page. `from` is the offset of the first instance, counted from 0, and `size` is the number of instances to request. The second output, `nextPageFcn`, lists the next page with the same options and advances the offset by the number of instances the page held, so it also pages through a server that returns fewer instances than `size`. It returns an empty array once the listing is exhausted:

```matlab
[datasetVersions, nextPage] = kglist("DatasetVersion", space="dataset", size=100, Server="PROD");
allDatasetVersions = datasetVersions;
while ~isempty(datasetVersions)
    [datasetVersions, nextPage] = nextPage();
    allDatasetVersions = [allDatasetVersions, datasetVersions]; %#ok<AGROW>
end
```

## Read linked instances

`kglist` and `kgpull` return a linked instance as a reference that holds only its KG identifier, in the `id` property. Its other properties are empty until the reference is resolved. For a property with one linked type, such as a `DatasetVersion`'s `repository` (a `FileRepository`), the reference is an instance of that type whose `IsReference` property is true, so its `IRI` is empty after listing:

```matlab
datasetVersion = allDatasetVersions(1);
datasetVersion.repository.IsReference   % true
```

A property that can link to several types, such as `author` (a `Person`, `Organization` or `Consortium`), holds an `openminds.base.MixedTypeSet` that wraps the reference.

`resolve` downloads the linked instance and returns it. Resolving a mixed-type property returns a cell array, since its instances can be of different classes:

```matlab
repository = datasetVersion.repository.resolve();
repository.IRI
```

`resolve` downloads from the server in the `DefaultServer` preference, whatever `Server` the instance was listed from. To resolve links of instances read from `PROD`, set `omkg.setpref("DefaultServer", "PROD")` first.

`kgpull` resolves links while it downloads, from the server given by its `Server` option. `NumLinksToResolve` sets how many orders of links it follows, and each order is fetched in one bulk request:

```matlab
datasetVersion = kgpull(datasetVersionId, NumLinksToResolve=1, Server="PROD");
datasetVersion.repository.IRI
```

Each `resolve` call is one KG request. To read one linked type for many listed instances, list that type in its space and join the two lists on `id`. A `DatasetVersion` without a repository has an empty `repository`, so build the identifiers one per dataset version:

```matlab
% allRepositories: every FileRepository in the "dataset" space, paged as above
repositoryIds = strings(1, numel(allDatasetVersions));
for i = 1:numel(allDatasetVersions)
    if ~isempty(allDatasetVersions(i).repository)
        repositoryIds(i) = allDatasetVersions(i).repository.id;
    end
end
[hasRepository, repositoryIndex] = ismember(repositoryIds, [allRepositories.id]);
```

Controlled terms, such as a `Species`, are matched to the local openMINDS library. Under the default `ControlledInstanceIdentity` preference, `"openminds"`, a link to a controlled term becomes the matching library instance, with its properties filled in, when the toolbox knows the term's openMINDS identity. It keeps these identities in a cache. `kgpull` downloads the identities of the controlled terms it meets that are not in the cache. `kglist` uses only the cache, and leaves a link to a term that is not in it as a reference. To fill the cache before listing, run:

```matlab
omkg.downloadControlledInstances(Server="PROD")
```

A controlled term the local library does not have stays a reference, with the warning `OMKG:ConvertKgNode:ControlledInstanceNotInLibrary`.

## Warnings while listing

Some KG instances hold properties that openMINDS v4 does not declare, for example a `type` on `DatasetVersion`. Their values are dropped, with the warning `OMKG:ConvertKgNode:UnsupportedProperty` naming the type and property. To hide it:

```matlab
warning("off", "OMKG:ConvertKgNode:UnsupportedProperty")
```
