### Functions to write output
function write_parameters(output::IO, pars::Parameters) # function to write out parameters
    T = typeof(pars)
    for name in fieldnames(T)
        param_name = getfield(pars,name)
        println( output, "# parameter: ",name, " = ",string(param_name))        
    end
end

function write_metadata( output::IO ) # function to write out extra file metadata
    (path, prog) = splitdir( @__FILE__ )
    println( output, "# file created by code in ",prog )
    t = now()
    println( output, "# file created on ",Dates.format(t, "yyyy-mm-dd at HH:MM:SS") )
end

function write_state(
    event_file::IO,
    system::FactoryState,
    event::Event,
    timing::String
)

    if typeof(event) <: Comp
        if event.server == 1
            type_of_event = string("FCD")
        else
            type_of_event = string("RfD")
        end
    else
        type_of_event = typeof(event)
    end

    if system.in_service[1]==nothing
        curr_machine = 0
    else
        curr_machine =1
    end

    if system.in_service[2]==nothing
        curr_assembly = 0
    else
        curr_assembly =1
    end

    println(event_file,
        system.time,",",
        event.id,",",
        type_of_event,",",
        event.khid,",",
        timing,",",
        length(system.kh_queues[1]),",",
        length(system.kh_queues[2]),",",
        curr_machine,",",
        curr_assembly
        )
    
end


function write_entity(entity_file::IO, entity::KitHome)
 
    println(entity_file,
        entity.id,",",
        entity.arrival_time,",",
        entity.start_service_times[1],",",
        entity.completion_times[1],",",
        entity.start_service_times[2],",",
        entity.completion_times[2]
        )
end