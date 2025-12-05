import 'package:mysql1/mysql1.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/project.dart';
import '../models/person.dart';

// ==== CONFIGURAÇÃO MYSQL ====
class MySQLService {
  static late MySqlConnection _connection;  // Conexão única com MySQL
  
  // Inicializa conexão com banco de dados MySQL
  static Future<void> initialize() async {
    final settings = ConnectionSettings(
      host: '127.0.0.1',      // Endereço do servidor
      port: 3306,             // Porta padrão MySQL
      user: 'app',            // Usuário do banco
      password: 'MyApp@1234', // Senha de acesso
      db: 'gerenciador_projetos', // Nome do banco
    );
    
    try {
      _connection = await MySqlConnection.connect(settings);
      print('Conectado ao MySQL com sucesso!');
    } catch (e) {
      print('Dê uma olhada no Mysql $e');
      rethrow; // Propaga erro para ser tratado pelo DatabaseService
    }
  }

  // CRUD PARA PESSOAS ==============================================
  
  // Cria nova pessoa e retorna ID gerado
  static Future<int> createPerson(Person person) async {
    final result = await _connection.query(
      'INSERT INTO people (name, email, role, phone, createdAt) VALUES (?, ?, ?, ?, ?)',
      [
        person.name, 
        person.email, 
        person.role, 
        person.phone,
        person.createdAt.millisecondsSinceEpoch // Converte data para timestamp
      ]
    );
    return result.insertId!; // Retorna ID auto-incrementado
  }
  
  // Recupera todas as pessoas ordenadas por data de criação
  static Future<List<Person>> getPeople() async {
    final results = await _connection.query('SELECT * FROM people ORDER BY createdAt DESC');
    return results.map((row) => Person.fromMap(row.fields)).toList();
  }
  
  // Atualiza dados de uma pessoa existente
  static Future<void> updatePerson(int id, Person person) async {
    await _connection.query(
      'UPDATE people SET name = ?, email = ?, role = ?, phone = ? WHERE id = ?',
      [person.name, person.email, person.role, person.phone, id]
    );
  }
  
  // Remove pessoa do banco
  static Future<void> deletePerson(int id) async {
    await _connection.query('DELETE FROM people WHERE id = ?', [id]);
  }

  // CRUD PARA PROJETOS =============================================
  
  // Cria novo projeto
  static Future<int> createProject(Project project) async {
    // Converte lista de IDs para string (ex: "1,2,3")
    final teamMembersJson = project.teamMembers.isNotEmpty 
        ? _listToJson(project.teamMembers) 
        : null;
    
    final result = await _connection.query(
      'INSERT INTO projects (title, description, dueDate, status, createdAt, teamMembers) VALUES (?, ?, ?, ?, ?, ?)',
      [
        project.title,
        project.description,
        project.dueDate.millisecondsSinceEpoch, // Data como timestamp
        project.status,
        project.createdAt.millisecondsSinceEpoch,
        teamMembersJson
      ]
    );
    return result.insertId!;
  }
  
  // Recupera todos os projetos
  static Future<List<Project>> getProjects() async {
    final results = await _connection.query('SELECT * FROM projects');
    return results.map((row) {
      final fields = Map<String, dynamic>.from(row.fields);
      
      // Converte teamMembers para string (trata Blob do MySQL)
      fields['teamMembers'] = fields['teamMembers']?.toString() ?? '';
      
      return Project.fromMap(fields);
    }).toList();
  }
  
  // Atualiza projeto existente
  static Future<void> updateProject(int id, Project project) async {
    final teamMembersJson = project.teamMembers.isNotEmpty 
        ? _listToJson(project.teamMembers) 
        : null;
    
    await _connection.query(
      'UPDATE projects SET title = ?, description = ?, dueDate = ?, status = ?, teamMembers = ? WHERE id = ?',
      [
        project.title,
        project.description,
        project.dueDate.millisecondsSinceEpoch,
        project.status,
        teamMembersJson,
        id
      ]
    );
  }
  
  // Remove projeto do banco
  static Future<void> deleteProject(int id) async {
    await _connection.query('DELETE FROM projects WHERE id = ?', [id]);
  }

  // GERENCIAMENTO DE EQUIPE =======================================
  
  // Define equipe de um projeto
  static Future<void> setProjectTeam(int projectId, List<int> teamMembers) async {
    final teamMembersJson = _listToJson(teamMembers);
    await _connection.query(
      'UPDATE projects SET teamMembers = ? WHERE id = ?',
      [teamMembersJson, projectId]
    );
  }
  
  // Recupera equipe de um projeto específico
  static Future<List<int>> getProjectTeam(int projectId) async {
    final results = await _connection.query(
      'SELECT teamMembers FROM projects WHERE id = ?',
      [projectId]
    );
    
    if (results.isEmpty) return [];
    
    final teamMembers = results.first['teamMembers'];
    final teamStr = teamMembers?.toString() ?? '';
    
    if (teamStr.isEmpty) return [];
    
    // Converte string "1,2,3" para lista [1, 2, 3]
    return teamStr.split(',')
      .map((e) => int.tryParse(e.trim()) ?? 0)
      .where((id) => id > 0) // Filtra IDs válidos
      .toList();
  }

  // FUNÇÕES AUXILIARES ============================================
  
  // Converte lista para string separada por vírgulas
  static String _listToJson(List<int> list) {
    return list.join(',');
  }
  
  // Converte string separada por vírgulas para lista
  static List<int> _jsonToList(String json) {
    if (json.isEmpty) return [];
    return json.split(',').map((e) => int.parse(e.trim())).toList();
  }
}

// ==== DATABASE SERVICE PRINCIPAL ERRO ====
class DatabaseService {
  static bool useMySQL = true; // Controla se usa MySQL ou fallback
  
  DatabaseService();

  // Inicializa serviço (tenta MySQL primeiro)
  static Future<void> initialize() async {
    if (useMySQL) {
      await MySQLService.initialize();
    }
  }

  // ===== MÉTODOS PRINCIPAIS  ERRO =====
  
  // Retorna estatísticas do sistema
  Future<Map<String, dynamic>> getStats() async {
    final projects = await getProjects();
    final people = await getPeople();
    
    final totalProjects = projects.length;
    final totalPeople = people.length;
    
    // Conta projetos por status
    final completedProjects = projects.where((p) => p.status == 'Concluído').length;
    final inProgressProjects = projects.where((p) => p.status == 'Em Andamento').length;
    final pendingProjects = projects.where((p) => p.status == 'Pendente').length;
    
    return {
      'totalProjects': totalProjects,
      'totalPeople': totalPeople,
      'completedProjects': completedProjects,
      'inProgressProjects': inProgressProjects,
      'pendingProjects': pendingProjects,
    };
  }
  
  // MÉTODOS PARA PESSOAS ==========================================
  
  Future<List<Person>> getPeople() async {
    if (useMySQL) {
      try {
        return await MySQLService.getPeople();
      } catch (e) {
        print('Dê uma olhada no MySQL:$e');
        useMySQL = false;
        return _getPeopleFallback();
      }
    } else {
      return _getPeopleFallback();
    }
  }
  
  Future<int> addPerson(Person person) async {
    if (useMySQL) {
      try {
        return await MySQLService.createPerson(person);
      } catch (e) {
        print('Dê uma olhada no MySQL: $e');
        useMySQL = false;
        return _addPersonFallback(person);
      }
    } else {
      return _addPersonFallback(person);
    }
  }
  
  Future<void> updatePerson(int id, Person person) async {
    if (useMySQL) {
      try {
        await MySQLService.updatePerson(id, person);
      } catch (e) {
        print('Dê uma olhada no MySQL: $e');
        useMySQL = false;
        await _updatePersonFallback(id, person);
      }
    } else {
      await _updatePersonFallback(id, person);
    }
  }
  
  Future<void> deletePerson(int id) async {
    if (useMySQL) {
      try {
        await MySQLService.deletePerson(id);
      } catch (e) {
        print('Dê uma olhada no MySQL: $e');
        useMySQL = false;
        await _deletePersonFallback(id);
      }
    } else {
      await _deletePersonFallback(id);
    }
  }

  // MÉTODOS PARA PROJETOS =========================================
  
  Future<List<Project>> getProjects() async {
    if (useMySQL) {
      try {
        return await MySQLService.getProjects();
      } catch (e) {
        print('Dê uma olhada no MySQL: $e');
        useMySQL = false;
        return _getProjectsFallback();
      }
    } else {
      return _getProjectsFallback();
    }
  }
  
  Future<int> addProject(Project project) async {
    if (useMySQL) {
      try {
        return await MySQLService.createProject(project);
      } catch (e) {
        print('Dê uma olhada no MySQL: $e');
        useMySQL = false;
        return _addProjectFallback(project);
      }
    } else {
      return _addProjectFallback(project);
    }
  }
  
  Future<void> updateProject(int id, Project project) async {
    if (useMySQL) {
      try {
        await MySQLService.updateProject(id, project);
      } catch (e) {
        print('Dê uma olhada no MySQL: $e');
        useMySQL = false;
        await _updateProjectFallback(id, project);
      }
    } else {
      await _updateProjectFallback(id, project);
    }
  }
  
  Future<void> deleteProject(int id) async {
    if (useMySQL) {
      try {
        await MySQLService.deleteProject(id);
      } catch (e) {
        print('Dê uma olhada no MySQL: $e');
        useMySQL = false;
        await _deleteProjectFallback(id);
      }
    } else {
      await _deleteProjectFallback(id);
    }
  }

  Future<void> setProjectTeam(int projectId, List<int> teamMembers) async {
    if (useMySQL) {
      try {
        await MySQLService.setProjectTeam(projectId, teamMembers);
      } catch (e) {
        print('Dê uma olhada no MySQL: $e');
        useMySQL = false;
        await _setProjectTeamFallback(projectId, teamMembers);
      }
    } else {
      await _setProjectTeamFallback(projectId, teamMembers);
    }
  }

  // ===== Falhas ====================
  // Usados quando MySQL não está disponível
  static Future<List<Person>> _getPeopleFallback() async {
    final prefs = await SharedPreferences.getInstance();
    final peopleString = prefs.getString('people') ?? '[]';
    final List<dynamic> peopleJson = json.decode(peopleString);l
    return peopleJson.map((item) => Person.fromMap(item)).toList();
  }
  
  static Future<int> _addPersonFallback(Person person) async {
    final prefs = await SharedPreferences.getInstance();
    final people = await _getPeopleFallback();
    
    final newId = people.isEmpty ? 1 : (people.last.id ?? 0) + 1;
    final newPerson = Person(
      id: newId,
      name: person.name,
      email: person.email,
      role: person.role,
      phone: person.phone,
      createdAt: person.createdAt,
    );
    
    people.add(newPerson);
    await prefs.setString('people', json.encode(people.map((p) => p.toMap()).toList()));
    return newId;
  }
  
  static Future<void> _updatePersonFallback(int id, Person person) async {
    final prefs = await SharedPreferences.getInstance();
    final people = await _getPeopleFallback();
    
    final index = people.indexWhere((p) => p.id == id);
    if (index != -1) {
      people[index] = person;
      await prefs.setString('people', json.encode(people.map((p) => p.toMap()).toList()));
    }
  }
  
  static Future<void> _deletePersonFallback(int id) async {
    final prefs = await SharedPreferences.getInstance();
    final people = await _getPeopleFallback();
    
    people.removeWhere((p) => p.id == id);
    await prefs.setString('people', json.encode(people.map((p) => p.toMap()).toList()));
  }
  
  static Future<List<Project>> _getProjectsFallback() async {
    final prefs = await SharedPreferences.getInstance();
    final projectsString = prefs.getString('projects') ?? '[]';
    final List<dynamic> projectsJson = json.decode(projectsString);
    return projectsJson.map((item) => Project.fromMap(item)).toList();
  }
  
  // CORREÇÃO: Nome do método estava errado (_addProjectERROS)
  static Future<int> _addProjectFallback(Project project) async {
    final prefs = await SharedPreferences.getInstance();
    final projects = await _getProjectsFallback();
    
    final newId = projects.isEmpty ? 1 : (projects.last.id ?? 0) + 1;
    final newProject = Project(
      id: newId,
      title: project.title,
      description: project.description,
      dueDate: project.dueDate,
      status: project.status,
      createdAt: project.createdAt,
      teamMembers: project.teamMembers,
    );
    
    projects.add(newProject);
    await prefs.setString('projects', json.encode(projects.map((p) => p.toMap()).toList()));
    return newId;
  }
  
  static Future<void> _updateProjectFallback(int id, Project project) async {
    final prefs = await SharedPreferences.getInstance();
    final projects = await _getProjectsFallback();
    
    final index = projects.indexWhere((p) => p.id == id);
    if (index != -1) {
      projects[index] = project;
      await prefs.setString('projects', json.encode(projects.map((p) => p.toMap()).toList()));
    }
  }
  
  static Future<void> _deleteProjectFallback(int id) async {
    final prefs = await SharedPreferences.getInstance();
    final projects = await _getProjectsFallback();
    
    projects.removeWhere((p) => p.id == id);
    await prefs.setString('projects', json.encode(projects.map((p) => p.toMap()).toList()));
  }
  
  static Future<void> _setProjectTeamFallback(int projectId, List<int> teamMembers) async {
    final prefs = await SharedPreferences.getInstance();
    final projects = await _getProjectsFallback();
    
    final index = projects.indexWhere((p) => p.id == projectId);
    if (index != -1) {
      projects[index].teamMembers = teamMembers;
      await prefs.setString('projects', json.encode(projects.map((p) => p.toMap()).toList()));
    }
  }
}