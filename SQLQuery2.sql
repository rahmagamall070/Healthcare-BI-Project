USE Healthcare_BI_Project;
GO

-- 1. إنشاء جدول بُعد المرضى (Dim_Patient)
CREATE TABLE Dim_Patient (
    Patient_Key INT IDENTITY(1,1) PRIMARY KEY,
    Patient_ID VARCHAR(50),
    Age INT,
    Age_Group VARCHAR(20),
    Gender VARCHAR(20)
);

-- 2. إنشاء جدول بُعد الحالة الطبية (Dim_Medical_Condition)
CREATE TABLE Dim_Medical_Condition (
    Condition_Key INT IDENTITY(1,1) PRIMARY KEY,
    Disease VARCHAR(50),
    Severity VARCHAR(20)
);

-- 3. إنشاء جدول بُعد نوع الدخول والخدمات (Dim_Admission)
CREATE TABLE Dim_Admission (
    Admission_Key INT IDENTITY(1,1) PRIMARY KEY,
    Admission_Type VARCHAR(20),
    Bed_Required VARCHAR(10),
    ICU_Required VARCHAR(10)
);

-- 4. إنشاء جدول بُعد التاريخ (Dim_Date)
CREATE TABLE Dim_Date (
    Date_Key INT PRIMARY KEY,
    Full_Date DATE,
    Year INT,
    Quarter VARCHAR(5),
    Month_Number INT,
    Month_Name VARCHAR(20),
    Day_Name VARCHAR(20)
);

-- 5. إنشاء جدول الحقائق الرئيسي (Fact_Hospital_Visits)
CREATE TABLE Fact_Hospital_Visits (
    Visit_Fact_ID INT IDENTITY(1,1) PRIMARY KEY,
    Patient_Key INT FOREIGN KEY REFERENCES Dim_Patient(Patient_Key),
    Condition_Key INT FOREIGN KEY REFERENCES Dim_Medical_Condition(Condition_Key),
    Admission_Key INT FOREIGN KEY REFERENCES Dim_Admission(Admission_Key),
    Date_Key INT FOREIGN KEY REFERENCES Dim_Date(Date_Key),
    Length_of_Stay INT,
    Is_ICU_Required INT,
    Is_Bed_Required INT,
    Estimated_Cost DECIMAL(10,2)
);
GO

-- ==========================================================
-- تعبئة الجداول تلقائياً من الجدول النظيف (Staging_Hospital_Clean_SSIS)
-- ==========================================================

INSERT INTO Dim_Patient (Patient_ID, Age, Age_Group, Gender)
SELECT DISTINCT 
    Patient_ID,
    Age,
    CASE 
        WHEN Age < 18 THEN 'Child (<18)'
        WHEN Age BETWEEN 18 AND 35 THEN 'Young Adult (18-35)'
        WHEN Age BETWEEN 36 AND 60 THEN 'Middle Aged (36-60)'
        ELSE 'Senior (60+)'
    END AS Age_Group,
    Gender
FROM Staging_Hospital_Clean_SSIS;

INSERT INTO Dim_Medical_Condition (Disease, Severity)
SELECT DISTINCT Disease, Severity
FROM Staging_Hospital_Clean_SSIS;

INSERT INTO Dim_Admission (Admission_Type, Bed_Required, ICU_Required)
SELECT DISTINCT Admission_Type, Bed_Required, ICU_Required
FROM Staging_Hospital_Clean_SSIS;

INSERT INTO Dim_Date (Date_Key, Full_Date, Year, Quarter, Month_Number, Month_Name, Day_Name)
SELECT DISTINCT 
    CAST(FORMAT(Visit_Date, 'yyyyMMdd') AS INT) AS Date_Key,
    Visit_Date,
    YEAR(Visit_Date),
    'Q' + CAST(DATEPART(QUARTER, Visit_Date) AS VARCHAR(1)),
    MONTH(Visit_Date),
    DATENAME(MONTH, Visit_Date),
    DATENAME(WEEKDAY, Visit_Date)
FROM Staging_Hospital_Clean_SSIS
WHERE Visit_Date IS NOT NULL;

INSERT INTO Fact_Hospital_Visits (
    Patient_Key, Condition_Key, Admission_Key, Date_Key, 
    Length_of_Stay, Is_ICU_Required, Is_Bed_Required, Estimated_Cost
)
SELECT 
    p.Patient_Key,
    c.Condition_Key,
    a.Admission_Key,
    CAST(FORMAT(s.Visit_Date, 'yyyyMMdd') AS INT) AS Date_Key,
    s.Length_of_Stay,
    CASE WHEN UPPER(TRIM(s.ICU_Required)) = 'YES' THEN 1 ELSE 0 END AS Is_ICU_Required,
    CASE WHEN UPPER(TRIM(s.Bed_Required)) = 'YES' THEN 1 ELSE 0 END AS Is_Bed_Required,
    (s.Length_of_Stay * CASE WHEN UPPER(TRIM(s.ICU_Required)) = 'YES' THEN 3500 ELSE 1200 END) + 300 AS Estimated_Cost
FROM Staging_Hospital_Clean_SSIS s
JOIN Dim_Patient p ON s.Patient_ID = p.Patient_ID
JOIN Dim_Medical_Condition c ON s.Disease = c.Disease AND s.Severity = c.Severity
JOIN Dim_Admission a ON s.Admission_Type = a.Admission_Type AND s.Bed_Required = a.Bed_Required AND s.ICU_Required = a.ICU_Required;
GO

-- التأكد من عدد الصفوف النهائية
SELECT COUNT(*) AS Total_Fact_Records FROM Fact_Hospital_Visits;
