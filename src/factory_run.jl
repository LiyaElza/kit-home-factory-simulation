using DataStructures
using Distributions
using StableRNGs
using Dates

include("factory_fns.jl")
include("factory_output.jl")

function main()
    # initialise
    n_servers = 2
    seed = 1
    maxT = 10000.0
    ia_time = [99.9, 999.9]
    machine_time = [99.0,99.0]
    assembly_time = [99.0]
    factory_space = 99
    time_units = "hours"
    pars = Parameters(
        n_servers,
        seed,
        maxT,
        ia_time,
        machine_time,
        assembly_time,
        factory_space,
        time_units,
    )

    # file directory and name
    dir = string("./data/seed",string(pars.seed)) # define the directory name
    mkpath(dir) # this creates the directory
    file_kh = string(dir,"/kh_maxT",string(maxT),"_space",factory_space,".csv")  # the name of the entities data file
    file_factory = string(dir,"/factory_maxT",string(maxT),"_space",factory_space,".csv")      # the name of the state data file
    fref_kh = open(file_kh, "w") # open the file for writing
    fref_factory = open(file_factory, "w")       # open the file for writing

    write_metadata(fref_kh)
    write_metadata(fref_factory)
    write_parameters(fref_kh, pars)
    write_parameters(fref_factory, pars)

   # headers
    println(
        fref_kh,
        "entid,arr_time,start_machine,FCD_time,start_assembly,RfD_time",
    )
    println(
        fref_factory,
        "tim,evid,ev_type,khid,B/A,num_queue1,num_queue2,machine,assembly",
    )

    # run the actual simulation
    (factory, Rfns) = initialise(pars)
    println("factory time = ",factory.time,", factory = ",factory)
    run!(factory, pars, Rfns, fref_factory, fref_kh)

    # remember to close the files
    close(fref_kh)
    close(fref_factory)
end
main()
