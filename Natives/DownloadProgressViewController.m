#import "DownloadProgressViewController.h"

static void *TotalProgressObserverContext = &TotalProgressObserverContext;

@interface DownloadProgressViewController ()
@property NSArray<NSProgress *> *rows;
@end

@implementation DownloadProgressViewController

- (instancetype)initWithTask:(MinecraftResourceDownloadTask *)task {
    self = [super init];
    if (self) self.task = task;
    return self;
}

- (void)loadView {
    [super loadView];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(actionClose)];
    self.tableView.allowsSelection = NO;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self.task.textProgress addObserver:self forKeyPath:@"fractionCompleted" options:NSKeyValueObservingOptionInitial context:TotalProgressObserverContext];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [self.task.textProgress removeObserver:self forKeyPath:@"fractionCompleted" context:TotalProgressObserverContext];
}

- (void)actionClose {
    [self.navigationController dismissViewControllerAnimated:YES completion:nil];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if (context != TotalProgressObserverContext) {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        self.title = self.task.textProgress.localizedDescription;
        NSArray *rows = [self.task downloadRowsIfCountChanged:self.rows.count];
        if (rows) {
            self.rows = rows;
            [self.tableView reloadData];
        } else {
            for (NSIndexPath *indexPath in self.tableView.indexPathsForVisibleRows) {
                [self updateCell:[self.tableView cellForRowAtIndexPath:indexPath] atRow:indexPath.row];
            }
        }
    });
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.rows.count;
}

- (void)updateCell:(UITableViewCell *)cell atRow:(NSInteger)row {
    NSProgress *progress = self.rows[row];
    cell.textLabel.text = progress.userInfo[DownloadDisplayNameKey];
    cell.detailTextLabel.text = progress.localizedAdditionalDescription;
    cell.accessoryType = progress.finished ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"cell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"cell"];
    }
    [self updateCell:cell atRow:indexPath.row];
    return cell;
}

@end
