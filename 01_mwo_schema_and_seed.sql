
/* MWO MVP schema + synthetic seed data. SQL Server 2019+ recommended.
   Run in a new database. Change seeded passwords before any shared demo. */
IF DB_ID(N'MwoDb') IS NULL CREATE DATABASE MwoDb;
GO
USE MwoDb;
GO

CREATE SEQUENCE dbo.WorkOrderNumberSeq AS INT START WITH 1 INCREMENT BY 1;
GO

CREATE TABLE dbo.Users (
    Id UNIQUEIDENTIFIER NOT NULL CONSTRAINT PK_Users PRIMARY KEY DEFAULT NEWSEQUENTIALID(),
    UserName NVARCHAR(100) NOT NULL,
    NormalizedUserName NVARCHAR(100) NOT NULL,
    Email NVARCHAR(256) NOT NULL,
    DisplayName NVARCHAR(150) NOT NULL,
    PasswordHash NVARCHAR(500) NOT NULL,
    IsActive BIT NOT NULL CONSTRAINT DF_Users_IsActive DEFAULT 1,
    CreatedAtUtc DATETIME2(3) NOT NULL CONSTRAINT DF_Users_Created DEFAULT SYSUTCDATETIME(),
    CONSTRAINT UQ_Users_UserName UNIQUE (NormalizedUserName),
    CONSTRAINT UQ_Users_Email UNIQUE (Email)
);
CREATE TABLE dbo.Roles (
    Id INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Roles PRIMARY KEY,
    Name NVARCHAR(100) NOT NULL CONSTRAINT UQ_Roles_Name UNIQUE
);
CREATE TABLE dbo.UserRoles (
    UserId UNIQUEIDENTIFIER NOT NULL,
    RoleId INT NOT NULL,
    CONSTRAINT PK_UserRoles PRIMARY KEY(UserId, RoleId),
    CONSTRAINT FK_UserRoles_Users FOREIGN KEY(UserId) REFERENCES dbo.Users(Id),
    CONSTRAINT FK_UserRoles_Roles FOREIGN KEY(RoleId) REFERENCES dbo.Roles(Id)
);
CREATE TABLE dbo.WorkOrders (
    Id UNIQUEIDENTIFIER NOT NULL CONSTRAINT PK_WorkOrders PRIMARY KEY DEFAULT NEWSEQUENTIALID(),
    Number NVARCHAR(20) NOT NULL CONSTRAINT UQ_WorkOrders_Number UNIQUE,
    Title NVARCHAR(200) NOT NULL,
    Description NVARCHAR(4000) NOT NULL,
    Category NVARCHAR(30) NOT NULL,
    Priority NVARCHAR(20) NOT NULL,
    Plant NVARCHAR(200) NOT NULL,
    Line NVARCHAR(100) NULL,
    AssetTag NVARCHAR(50) NULL,
    RequesterId UNIQUEIDENTIFIER NOT NULL,
    TechnicianId UNIQUEIDENTIFIER NULL,
    SupervisorId UNIQUEIDENTIFIER NULL,
    DueDate DATE NULL,
    HoldReason NVARCHAR(2000) NULL,
    WorkPerformed NVARCHAR(4000) NULL,
    DowntimeMinutes INT NULL,
    CompletionNotes NVARCHAR(4000) NULL,
    Status NVARCHAR(30) NOT NULL CONSTRAINT DF_WorkOrders_Status DEFAULT 'Draft',
    CreatedAtUtc DATETIME2(3) NOT NULL CONSTRAINT DF_WorkOrders_Created DEFAULT SYSUTCDATETIME(),
    CompletedAtUtc DATETIME2(3) NULL,
    UpdatedAtUtc DATETIME2(3) NOT NULL CONSTRAINT DF_WorkOrders_Updated DEFAULT SYSUTCDATETIME(),
    RowVersion ROWVERSION NOT NULL,
    CONSTRAINT FK_WorkOrders_Requester FOREIGN KEY(RequesterId) REFERENCES dbo.Users(Id),
    CONSTRAINT FK_WorkOrders_Technician FOREIGN KEY(TechnicianId) REFERENCES dbo.Users(Id),
    CONSTRAINT FK_WorkOrders_Supervisor FOREIGN KEY(SupervisorId) REFERENCES dbo.Users(Id),
    CONSTRAINT CK_WorkOrders_Category CHECK(Category IN ('Mechanical','Electrical','Hydraulic','Facility')),
    CONSTRAINT CK_WorkOrders_Priority CHECK(Priority IN ('Low','Medium','High','Emergency')),
    CONSTRAINT CK_WorkOrders_Status CHECK(Status IN ('Draft','Open','InProgress','OnHold','ReadyForReview','Completed','Cancelled')),
    CONSTRAINT CK_WorkOrders_Downtime CHECK(DowntimeMinutes IS NULL OR DowntimeMinutes BETWEEN 0 AND 10000)
);
CREATE INDEX IX_WorkOrders_Status_DueDate ON dbo.WorkOrders(Status, DueDate);
CREATE INDEX IX_WorkOrders_Priority ON dbo.WorkOrders(Priority);
CREATE INDEX IX_WorkOrders_Plant ON dbo.WorkOrders(Plant);
CREATE INDEX IX_WorkOrders_Technician ON dbo.WorkOrders(TechnicianId);
CREATE INDEX IX_WorkOrders_CreatedAt ON dbo.WorkOrders(CreatedAtUtc DESC);

CREATE TABLE dbo.WorkOrderHistory (
    Id BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_WorkOrderHistory PRIMARY KEY,
    WorkOrderId UNIQUEIDENTIFIER NOT NULL,
    ActorUserId UNIQUEIDENTIFIER NOT NULL,
    Action NVARCHAR(50) NOT NULL,
    FieldName NVARCHAR(100) NULL,
    OldValue NVARCHAR(MAX) NULL,
    NewValue NVARCHAR(MAX) NULL,
    Comment NVARCHAR(2000) NULL,
    OccurredAtUtc DATETIME2(3) NOT NULL CONSTRAINT DF_History_Occurred DEFAULT SYSUTCDATETIME(),
    CONSTRAINT FK_History_WorkOrders FOREIGN KEY(WorkOrderId) REFERENCES dbo.WorkOrders(Id),
    CONSTRAINT FK_History_Actor FOREIGN KEY(ActorUserId) REFERENCES dbo.Users(Id)
);
CREATE INDEX IX_History_WorkOrder_Time ON dbo.WorkOrderHistory(WorkOrderId, OccurredAtUtc DESC);

CREATE TABLE dbo.WorkOrderComments (
    Id BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_WorkOrderComments PRIMARY KEY,
    WorkOrderId UNIQUEIDENTIFIER NOT NULL,
    UserId UNIQUEIDENTIFIER NOT NULL,
    Body NVARCHAR(2000) NOT NULL,
    CreatedAtUtc DATETIME2(3) NOT NULL CONSTRAINT DF_Comments_Created DEFAULT SYSUTCDATETIME(),
    CONSTRAINT FK_Comments_WorkOrders FOREIGN KEY(WorkOrderId) REFERENCES dbo.WorkOrders(Id),
    CONSTRAINT FK_Comments_Users FOREIGN KEY(UserId) REFERENCES dbo.Users(Id)
);
CREATE TABLE dbo.Attachments (
    Id UNIQUEIDENTIFIER NOT NULL CONSTRAINT PK_Attachments PRIMARY KEY DEFAULT NEWSEQUENTIALID(),
    WorkOrderId UNIQUEIDENTIFIER NOT NULL,
    UploadedByUserId UNIQUEIDENTIFIER NOT NULL,
    FileName NVARCHAR(255) NOT NULL,
    ContentType NVARCHAR(150) NOT NULL,
    FileSizeBytes BIGINT NOT NULL,
    StorageKey NVARCHAR(500) NOT NULL,
    ScanStatus NVARCHAR(20) NOT NULL DEFAULT 'Scanning',
    UploadedAtUtc DATETIME2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    IsDeleted BIT NOT NULL DEFAULT 0,
    DeletedByUserId UNIQUEIDENTIFIER NULL,
    DeletedAtUtc DATETIME2(3) NULL,
    CONSTRAINT FK_Attachments_WorkOrders FOREIGN KEY(WorkOrderId) REFERENCES dbo.WorkOrders(Id),
    CONSTRAINT FK_Attachments_Uploader FOREIGN KEY(UploadedByUserId) REFERENCES dbo.Users(Id),
    CONSTRAINT FK_Attachments_Deleter FOREIGN KEY(DeletedByUserId) REFERENCES dbo.Users(Id),
    CONSTRAINT CK_Attachments_Size CHECK(FileSizeBytes BETWEEN 1 AND 26214400),
    CONSTRAINT CK_Attachments_Scan CHECK(ScanStatus IN ('Scanning','Clean','Blocked','Failed'))
);
CREATE INDEX IX_Attachments_WorkOrder ON dbo.Attachments(WorkOrderId, IsDeleted);

CREATE TABLE dbo.NotificationOutbox (
    Id BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_NotificationOutbox PRIMARY KEY,
    EventKey NVARCHAR(150) NOT NULL,
    Recipient NVARCHAR(256) NOT NULL,
    Channel NVARCHAR(20) NOT NULL,
    PayloadJson NVARCHAR(MAX) NOT NULL,
    Status NVARCHAR(20) NOT NULL DEFAULT 'Pending',
    Attempts INT NOT NULL DEFAULT 0,
    NextAttemptAtUtc DATETIME2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    LastError NVARCHAR(1000) NULL,
    CreatedAtUtc DATETIME2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    SentAtUtc DATETIME2(3) NULL,
    CONSTRAINT UQ_Outbox_Event_Recipient_Channel UNIQUE(EventKey, Recipient, Channel),
    CONSTRAINT CK_Outbox_Channel CHECK(Channel IN ('Email','Teams')),
    CONSTRAINT CK_Outbox_Status CHECK(Status IN ('Pending','Processing','Sent','DeadLetter'))
);
CREATE INDEX IX_Outbox_Pending ON dbo.NotificationOutbox(Status, NextAttemptAtUtc);

INSERT dbo.Roles(Name) VALUES ('Mwo.Requester'),('Mwo.Technician'),('Mwo.Supervisor');

-- Synthetic demo accounts share this ASP.NET Core Identity V3 hash.
-- Demo password: ChangeMe!2026. Change these credentials before any shared use.
INSERT dbo.Users(Id,UserName,NormalizedUserName,Email,DisplayName,PasswordHash) VALUES
('11111111-1111-4111-8111-111111111111','requester','REQUESTER','requester@mwo.local','MWO Requester','AQAAAAIAAYagX6QGefrhy8jaVxr1uOgDSEeU8d9Cz5gHsUuX/WNMAkaxj6pT467hRrnw0PVFSzRj'),
('22222222-2222-4222-8222-222222222222','technician','TECHNICIAN','technician@mwo.local','MWO Technician','AQAAAAIAAYagX6QGefrhy8jaVxr1uOgDSEeU8d9Cz5gHsUuX/WNMAkaxj6pT467hRrnw0PVFSzRj'),
('33333333-3333-4333-8333-333333333333','supervisor','SUPERVISOR','supervisor@mwo.local','MWO Supervisor','AQAAAAIAAYagX6QGefrhy8jaVxr1uOgDSEeU8d9Cz5gHsUuX/WNMAkaxj6pT467hRrnw0PVFSzRj');
INSERT dbo.UserRoles(UserId,RoleId)
SELECT u.Id,r.Id FROM dbo.Users u CROSS JOIN dbo.Roles r
WHERE (u.UserName='requester' AND r.Name='Mwo.Requester')
   OR (u.UserName='technician' AND r.Name='Mwo.Technician')
   OR (u.UserName='supervisor' AND r.Name='Mwo.Supervisor');

INSERT dbo.WorkOrders(Number,Title,Description,Category,Priority,Plant,Line,AssetTag,RequesterId,TechnicianId,SupervisorId,DueDate,Status)
VALUES
('MWO-2026-0001','Conveyor motor vibration','Abnormal vibration observed near drive end.','Mechanical','High','Acme Rockets - Plant 1','Line A','AT-1001','11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222','33333333-3333-4333-8333-333333333333',DATEADD(day,2,CONVERT(date,GETDATE())),'Open'),
('MWO-2026-0002','Panel indicator failure','Main panel indicator lamp is not working.','Electrical','Medium','Acme Rockets - Plant 1','Line B','AT-1002','11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222','33333333-3333-4333-8333-333333333333',DATEADD(day,-1,CONVERT(date,GETDATE())),'InProgress'),
('MWO-2026-0003','Hydraulic pressure fluctuation','Pressure drops intermittently during operation.','Hydraulic','Emergency','Acme Rockets - Plant 2','Press','AT-2001','11111111-1111-4111-8111-111111111111','22222222-2222-4222-8222-222222222222','33333333-3333-4333-8333-333333333333',DATEADD(day,1,CONVERT(date,GETDATE())),'ReadyForReview'),
('MWO-2026-0004','Warehouse lighting repair','Replace two faulty LED fixtures.','Facility','Low','Acme Rockets - Plant 1','Warehouse','AT-3001','11111111-1111-4111-8111-111111111111',NULL,NULL,NULL,'Draft');

INSERT dbo.WorkOrderHistory(WorkOrderId,ActorUserId,Action,FieldName,OldValue,NewValue,Comment)
SELECT Id,RequesterId,'Created','Status',NULL,'Open','Synthetic seed record'
FROM dbo.WorkOrders WHERE Number IN ('MWO-2026-0001','MWO-2026-0002','MWO-2026-0003','MWO-2026-0004');
GO
